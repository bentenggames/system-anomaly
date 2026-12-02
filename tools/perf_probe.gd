extends SceneTree
## Performance probe: plays the real game for a room with an invulnerable player and
## prints per-second load and cost figures.
##
##   Rendering costs (draw calls) need a display:
##     xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##         --resolution 1280x720 -s res://tools/perf_probe.gd -- [--room=4] [--stress] [--seconds=60]
##   CPU-only (scripts + physics):
##     godot --headless --path . --fixed-fps 60 -s res://tools/perf_probe.gd -- --stress
##
## --stress: room 4's mixed enemies with the alive cap raised to 150, plus an
## effect-heavy build (split bolt, chain, burn, poison, kill explosions).
## --fixed-fps runs frames back to back, so "frame ms" is the real cost of a frame
## on this machine (software rendering under Xvfb is much slower than a GPU; compare
## runs against each other, not against 16.7 ms).

var _seconds := 60
var _room := 4
var _stress := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			_seconds = int(arg.trim_prefix("--seconds="))
		elif arg.begins_with("--room="):
			_room = int(arg.trim_prefix("--room="))
		elif arg == "--stress":
			_stress = true
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	root.add_child(main)
	await process_frame
	main.enter_dungeon(0, 1)
	var dungeon := main.run.expedition.duplicate() as ExpeditionData
	dungeon.combat_pool = dungeon.combat_pool.duplicate()
	var is_boss := _room > dungeon.combat_pool.size()
	var data := (dungeon.boss_encounter if is_boss else dungeon.combat_pool[_room - 1]).duplicate() as EncounterData
	if data.boss == null:
		data.duration = float(_seconds) + 5.0
	if _stress:
		data.max_alive_start = 60
		data.max_alive_end = 150
		data.spawn_interval_start = 0.25
		data.spawn_interval_end = 0.15
		data.batch_size_start = 4
		data.batch_size_end = 6
		var entries: Array[SpawnEntry] = []
		for entry in data.spawn_table:
			var copy := entry.duplicate() as SpawnEntry
			copy.max_alive = copy.max_alive * 4 if copy.max_alive > 0 else 0
			entries.append(copy)
		data.spawn_table = entries
		main.run.stacks = {&"split_bolt": 2, &"arc_chain": 2, &"ignite": 2, &"venom": 2, &"volatile_bolts": 2, &"quickcast": 3}
	if is_boss:
		dungeon.boss_encounter = data
		main.run.map.node(main.run.map.boss_id()).encounter = data
	else:
		dungeon.combat_pool[_room - 1] = data
	main.run.expedition = dungeon
	main.debug_fight(_room)
	var encounter := main.encounter
	encounter.player.debug_invulnerable = true
	print("room=%d (%s) stress=%s" % [_room, data.display_name, _stress])
	print("sec | enemies e_proj orbs effects nodes | frame_ms | draw_calls primitives")
	var rows: Array[Dictionary] = []
	var moves: Array[StringName] = [&"move_right", &"move_down", &"move_left", &"move_up"]
	for second in _seconds:
		if not encounter.is_running():
			break
		# Walk a slow square so XP gets collected and the crowd keeps moving.
		var action := moves[(second / 3) % 4]
		Input.action_press(action)
		var frame_ms := 0.0
		var worst_ms := 0.0
		var draws := 0.0
		var prims := 0.0
		for f in 60:
			var t0 := Time.get_ticks_usec()
			await process_frame
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			frame_ms += ms
			worst_ms = maxf(worst_ms, ms)
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		Input.action_release(action)
		var row := {
			"enemies": encounter.alive_enemies,
			"eproj": encounter.enemy_projectiles_layer.get_child_count(),
			"orbs": encounter.pickups_layer.get_child_count(),
			"effects": encounter.effects_layer.get_child_count(),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"frame": frame_ms / 60.0, "worst": worst_ms, "draws": draws / 60.0, "prims": prims / 60.0,
		}
		rows.append(row)
		if second % 5 == 4 or second == 0:
			print("%3d | %7d %6d %4d %7d %5d | %8.2f | %10.0f %10.0f" % [second + 1, row["enemies"], row["eproj"], row["orbs"],
				row["effects"], row["nodes"], row["frame"], row["draws"], row["prims"]])
	_summary("early (s1-10)", rows.slice(0, mini(10, rows.size())))
	_summary("late (last 10 s)", rows.slice(maxi(rows.size() - 10, 0)))
	quit(0)


func _summary(label: String, rows: Array[Dictionary]) -> void:
	var keys := ["enemies", "eproj", "effects", "frame", "worst", "draws", "nodes"]
	var avg := {}
	for key: String in keys:
		var total := 0.0
		for row in rows:
			total += row[key] if key != "worst" else 0.0
		avg[key] = total / maxf(rows.size(), 1.0)
	var worst := 0.0
	for row in rows:
		worst = maxf(worst, row["worst"])
	print("SUMMARY %-16s enemies=%.0f enemy_projectiles=%.0f effects=%.0f frame_ms=%.2f worst_frame_ms=%.1f draw_calls=%.0f nodes=%.0f" % [
		label, avg["enemies"], avg["eproj"], avg["effects"], avg["frame"], worst, avg["draws"], avg["nodes"]])
