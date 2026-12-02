extends SceneTree
## Drives the real main scene through the expedition and saves screenshots of key
## moments (enemy telegraphs, reward screen, every boss attack, results).
## Needs a rendering display (not --headless), e.g. on Linux:
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##       --resolution 1280x720 -s res://tools/capture_screenshots.gd -- --out=res://build/screenshots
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

	# Room 1: goblins.
	_main.begin()
	_protect()
	Input.action_press(&"move_right")
	await _seconds(1.5)
	Input.action_release(&"move_right")
	await _seconds(4.0)
	await _shot("02_room1_goblins")

	# Room 2: archers telegraph an aim line before shooting.
	_main.jump_to_room(1)
	_protect()
	if await _wait_for_state(&"archer", "windup", 20.0):
		await _seconds(0.5)
		await _shot("03_archer_aim_telegraph")
	await _seconds(0.6)
	await _shot("04_archer_arrows")

	# Room 3: brute charge lane, then the dazed punish window.
	_main.jump_to_room(2)
	_protect()
	if await _wait_for_state(&"brute", "windup", 25.0):
		await _seconds(0.6)
		await _shot("05_brute_charge_lane")
	if await _wait_for_state(&"brute", "recover", 5.0):
		await _seconds(0.3)
		await _shot("06_brute_dazed")

	# Finish the room to reach the reward screen.
	_main.encounter.elapsed = _main.encounter.data.duration
	await _seconds(0.3)
	await _shot("07_reward_screen")
	_main.choose_upgrade(0)
	await _frames(5)

	# Boss room: one screenshot per attack telegraph.
	_main.jump_to_room(_main.run.room_count() - 1)
	_protect()
	await _seconds(3.0)
	await _shot("08_boss_intro")
	var king := _main.encounter.boss.controller as GoblinKingController
	for attack: int in [GoblinKingController.Attack.CHARGE, GoblinKingController.Attack.VOLLEY, GoblinKingController.Attack.SLAM, GoblinKingController.Attack.SUMMON]:
		await _wait_until(func() -> bool: return king.phase == GoblinKingController.Phase.MOVE, 10.0)
		king.start_attack(attack as GoblinKingController.Attack)
		await _seconds(king._windup_time * 0.7)
		var name: String = ["charge", "volley", "slam", "summon"][attack]
		await _shot("09_boss_%d_%s_telegraph" % [attack, name])
		if attack == GoblinKingController.Attack.VOLLEY:
			await _seconds(king._windup_time * 0.3 + 0.5)
			await _shot("09_boss_1_volley_fired")
		if attack == GoblinKingController.Attack.CHARGE:
			await _wait_until(func() -> bool: return king.phase == GoblinKingController.Phase.RECOVER, 5.0)
			await _seconds(0.2)
			await _shot("09_boss_0_charge_vulnerable")
	# Phase 2.
	var boss := _main.encounter.boss
	boss.health.take_damage(boss.health.current - boss.health.max_health * 0.45)
	await _wait_until(func() -> bool: return king.phase == GoblinKingController.Phase.ROAR, 15.0)
	await _seconds(0.3)
	await _shot("10_boss_phase2_roar")
	await _wait_until(func() -> bool: return king.stage == 2 and king.phase == GoblinKingController.Phase.MOVE, 5.0)
	king.start_attack(GoblinKingController.Attack.SLAM)
	await _seconds(king._windup_time * 0.6)
	await _shot("11_boss_phase2_slam")

	_main.set_paused(true)
	await _frames(3)
	await _shot("12_paused")
	_main.set_paused(false)
	boss.take_hit(100000.0)
	await _frames(5)
	await _shot("13_expedition_complete")
	print("Screenshots written to %s" % ProjectSettings.globalize_path(_out_dir))
	quit(0)


func _protect() -> void:
	_main.encounter.player.debug_invulnerable = true


func _wait_for_state(enemy_id: StringName, state_prefix: String, timeout: float) -> bool:
	return await _wait_until(func() -> bool:
		for node in get_nodes_in_group(&"enemies"):
			var enemy := node as Enemy
			if enemy.data.id == enemy_id and enemy.state == Enemy.State.ACTIVE and enemy.controller.state_name().begins_with(state_prefix):
				return true
		return false, timeout)


func _wait_until(condition: Callable, timeout: float) -> bool:
	var frames := roundi(timeout * 60.0)
	for i in frames:
		if condition.call():
			return true
		await process_frame
	push_warning("capture: condition not met within %.1fs" % timeout)
	return false


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _seconds(seconds: float) -> void:
	await _frames(roundi(seconds * 60.0))


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(_out_dir.path_join(name + ".png"))
	print("saved ", name)
