extends SceneTree
## Performance probe: plays the real main scene for a full encounter with an
## invulnerable player and prints per-second load and cost figures.
##
##   Rendering costs (draw calls) need a display:
##     xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##         --resolution 1280x720 -s res://tools/perf_probe.gd
##   CPU-only (scripts + physics):
##     godot --headless --path . --fixed-fps 60 -s res://tools/perf_probe.gd
##
## --fixed-fps runs frames back to back, so "frame ms" is the real cost of a frame
## on this machine (software rendering under Xvfb is much slower than a GPU; compare
## runs against each other, not against 16.7 ms).

var _seconds := 60


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			_seconds = int(arg.trim_prefix("--seconds="))
	_run.call_deferred()


func _run() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	root.add_child(main)
	await process_frame
	main.begin()
	var encounter := main.encounter
	encounter.player.debug_invulnerable = true
	var data := encounter.data.duplicate() as EncounterData
	data.duration = float(_seconds) + 5.0
	encounter.data = data

	print("sec | enemies orbs effects nodes | frame_ms process_ms physics_ms | draw_calls objects primitives")
	var rows: Array[Dictionary] = []
	var moves: Array[StringName] = [&"move_right", &"move_down", &"move_left", &"move_up"]
	for second in _seconds:
		# Walk a slow square so XP gets collected and the crowd keeps moving.
		var action := moves[(second / 3) % 4]
		Input.action_press(action)
		var frame_ms := 0.0
		var process_ms := 0.0
		var physics_ms := 0.0
		var draws := 0.0
		var objects := 0.0
		var prims := 0.0
		for f in 60:
			var t0 := Time.get_ticks_usec()
			await process_frame
			frame_ms += (Time.get_ticks_usec() - t0) / 1000.0
			process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			physics_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		Input.action_release(action)
		var row := {
			"enemies": encounter.alive_enemies,
			"orbs": encounter.pickups_layer.get_child_count(),
			"effects": encounter.effects_layer.get_child_count(),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"frame": frame_ms / 60.0, "process": process_ms / 60.0, "physics": physics_ms / 60.0,
			"draws": draws / 60.0, "objects": objects / 60.0, "prims": prims / 60.0,
		}
		rows.append(row)
		if second % 5 == 4 or second == 0:
			print("%3d | %7d %4d %7d %5d | %8.2f %10.2f %10.2f | %10.0f %7.0f %10.0f" % [second + 1,
				row["enemies"], row["orbs"], row["effects"], row["nodes"],
				row["frame"], row["process"], row["physics"], row["draws"], row["objects"], row["prims"]])
	_summary("early (s1-10)", rows.slice(0, 10))
	_summary("late (last 10 s)", rows.slice(rows.size() - 10))
	quit(0)


func _summary(label: String, rows: Array[Dictionary]) -> void:
	var keys := ["enemies", "frame", "process", "physics", "draws", "nodes"]
	var avg := {}
	for key: String in keys:
		var total := 0.0
		for row in rows:
			total += row[key]
		avg[key] = total / rows.size()
	print("SUMMARY %-16s enemies=%.0f frame_ms=%.2f process_ms=%.2f physics_ms=%.2f draw_calls=%.0f nodes=%.0f" % [
		label, avg["enemies"], avg["frame"], avg["process"], avg["physics"], avg["draws"], avg["nodes"]])
