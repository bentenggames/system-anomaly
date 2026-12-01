extends SceneTree
## Drives the real main scene with scripted input and saves screenshots.
## Needs a rendering display (not --headless), e.g. on Linux CI:
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##       -s res://tools/capture_screenshots.gd -- --out=build/screenshots
##
## This is a visual smoke check, not a substitute for human playtesting.

var _out_dir := "res://build/screenshots"
var _main: GameFlow


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	root.add_child(_main)
	await _frames(10)
	await _shot("01_ready_screen")

	_main.begin()
	var encounter := _main.encounter
	encounter.player.debug_invulnerable = true
	Input.action_press(&"move_right")
	Input.action_press(&"move_up")
	await _seconds(1.2)
	Input.action_release(&"move_up")
	await _seconds(0.8)
	Input.action_release(&"move_right")
	await _seconds(2.0)
	await _shot("02_combat_early")

	# Cast Arcane Burst at the nearest enemy and capture the blast.
	var target := Targeting.find_nearest_enemy(encounter.player.global_position, get_nodes_in_group(&"enemies"), 400.0)
	var aim := target.global_position if target != null else encounter.player.global_position + Vector2(150, 0)
	encounter.player.active_ability.try_activate(aim)
	await _frames(4)
	await _shot("03_arcane_burst")

	encounter.player.request_dash()
	Input.action_press(&"move_left")
	await _frames(5)
	await _shot("04_dash")
	await _seconds(1.0)
	Input.action_release(&"move_left")

	await _seconds(20.0)
	await _shot("05_combat_mid")

	_main.set_paused(true)
	await _frames(3)
	await _shot("06_paused")
	_main.set_paused(false)

	encounter.player.debug_invulnerable = false
	encounter.player.take_damage(1000.0)
	await _frames(5)
	await _shot("07_defeat")

	_main.restart()
	_main.encounter.player.debug_invulnerable = true
	_main.encounter.data = _main.encounter.data.duplicate()
	_main.encounter.data.duration = 3.0
	await _seconds(3.5)
	await _shot("08_victory")
	print("Screenshots written to %s" % ProjectSettings.globalize_path(_out_dir))
	quit(0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _seconds(seconds: float) -> void:
	await _frames(roundi(seconds * 60.0))


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := _out_dir.path_join(name + ".png")
	image.save_png(path)
	print("saved ", path)
