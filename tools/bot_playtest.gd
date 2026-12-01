extends SceneTree
## Plays full encounters with a simple heuristic bot to get a rough difficulty signal.
## The bot uses the real input actions (move/dash) and the real ability call.
##
##   godot --headless --path . --fixed-fps 60 -s res://tools/bot_playtest.gd -- --runs=10 --mode=kite
##   modes: kite (moves away from threats, dashes, bursts clusters), idle (stands still)
##
## This is an automated proxy, NOT a human playtest. A bot that wins easily says the
## encounter is survivable; it says nothing about whether it is fun.

const ENCOUNTER_SCENE := "res://scenes/encounter/encounter.tscn"
const THREAT_RADIUS := 230.0
const WALL_MARGIN := 170.0

var _runs := 10
var _mode := "kite"
var _seed := 1000


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--runs="):
			_runs = int(arg.trim_prefix("--runs="))
		elif arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--seed="):
			_seed = int(arg.trim_prefix("--seed="))
	_run_all.call_deferred()


func _run_all() -> void:
	var wins := 0
	var totals := {"time": 0.0, "kills": 0, "xp": 0, "min_hp": 0.0, "hits": 0}
	print("mode=%s runs=%d" % [_mode, _runs])
	print("seed   result   time  kills   xp  min_hp  hits  dashes  bursts")
	for i in _runs:
		var r := await _play(_seed + i)
		wins += 1 if r["won"] else 0
		for key: String in totals:
			totals[key] += r[key]
		print("%-6d %-8s %5.1f  %5d %4d  %6.0f  %4d  %6d  %6d" % [_seed + i, "WIN" if r["won"] else "LOSS", r["time"], r["kills"], r["xp"], r["min_hp"], r["hits"], r["dashes"], r["bursts"]])
	var n := float(_runs)
	print("SUMMARY mode=%s win_rate=%d/%d avg_time=%.1f avg_kills=%.1f avg_xp=%.1f avg_min_hp=%.1f avg_hits=%.1f" % [
		_mode, wins, _runs, totals["time"] / n, totals["kills"] / n, totals["xp"] / n, totals["min_hp"] / n, totals["hits"] / n])
	quit(0)


func _play(run_seed: int) -> Dictionary:
	var encounter := (load(ENCOUNTER_SCENE) as PackedScene).instantiate() as Encounter
	encounter.data = encounter.data.duplicate()
	encounter.data.random_seed = run_seed
	root.add_child(encounter)
	var player := encounter.player
	var stats := {"min_hp": player.health.current, "hits": 0, "dashes": 0, "bursts": 0}
	player.damaged.connect(func(_a: float) -> void: stats["hits"] += 1)
	player.dashed.connect(func(_d: Vector2) -> void: stats["dashes"] += 1)
	player.active_ability.activated.connect(func(_c: Vector2, _h: int) -> void: stats["bursts"] += 1)
	while encounter.is_running():
		await physics_frame
		stats["min_hp"] = minf(stats["min_hp"], player.health.current)
		if _mode == "kite" and encounter.is_running():
			_steer(encounter, player)
	_release()
	var result := {
		"won": encounter.result == Encounter.Result.VICTORY, "time": encounter.elapsed,
		"kills": encounter.kills, "xp": encounter.xp, "min_hp": stats["min_hp"],
		"hits": stats["hits"], "dashes": stats["dashes"], "bursts": stats["bursts"],
	}
	encounter.queue_free()
	await process_frame
	return result


func _steer(encounter: Encounter, player: Player) -> void:
	var pos := player.global_position
	var away := Vector2.ZERO
	var nearest := INF
	var active: Array[Enemy] = []
	for node in get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		var offset := pos - enemy.global_position
		var d := maxf(offset.length(), 1.0)
		var weight := 1.0 if enemy.state == Enemy.State.ACTIVE else 0.4
		if enemy.state == Enemy.State.ACTIVE:
			active.append(enemy)
			nearest = minf(nearest, d)
		if d < THREAT_RADIUS:
			away += offset / d * (1.0 - d / THREAT_RADIUS) * weight

	# Keep away from walls so the bot does not corner itself.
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

	if nearest < 30.0 and player.dash_cooldown.is_ready():
		player.request_dash()
	if player.active_ability.cooldown.is_ready():
		var best := _best_burst_target(active, pos, player.active_ability.data)
		if best != Vector2.INF:
			player.active_ability.try_activate(best)


func _best_burst_target(active: Array[Enemy], pos: Vector2, data: ActiveAbilityData) -> Vector2:
	var best := Vector2.INF
	var best_count := 2  # need at least 3 enemies, or 1 enemy very close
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
