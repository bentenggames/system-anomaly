extends SceneTree
## Drives the real game and saves screenshots of key moments: town (character, shop,
## equipment), map, the resume prompt, room panels, enemy telegraphs, reward screen,
## every Goblin King attack, settlement with a level-up.
## Needs a rendering display (not --headless), e.g. on Linux:
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 60 \
##       --resolution 1280x720 -s res://tools/capture_screenshots.gd -- --out=res://build/screenshots
##
## This is a visual smoke check, not a substitute for human playtesting.

const SAVE_PATH := "user://screenshot_save.json"

var _out_dir := "res://build/screenshots"
var _main: GameFlow


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	_remove_save()
	await _launch()
	await _shot("01_town")
	_main.dev_console.open()
	_main.dev_console.submit("/help")
	await _frames(3)
	await _shot("01b_dev_console_help")
	_main.dev_console.close()
	_main.town.show_tab("settings")
	await _frames(3)
	await _shot("02_town_settings")
	_main.save.character.gold = 400
	_main.save.character.add_xp(180, _main.character_config)
	_main.town.show_tab("character")
	await _frames(3)
	await _shot("02b_town_character")
	_main.town.show_tab("shop")
	await _frames(3)
	await _shot("02c_town_shop")
	_main.buy_item(&"emberglass_wand")
	_main.town.show_tab("equipment")
	await _frames(3)
	await _shot("02d_town_equipment")
	_main.town.show_tab("dungeons")

	_main.enter_dungeon(0, 777)
	await _frames(5)
	_main.map_screen.view.hovered = _main.run.available_nodes()[0]
	await _shot("03_map")
	# Close and reopen the game: the saved expedition is offered for resuming.
	_main.queue_free()
	await _frames(3)
	await _launch()
	await _shot("03b_resume_prompt")
	_main.choose_option(0)
	await _frames(3)

	# Room panels (positioned on matching nodes on purpose, for the screenshot only).
	for entry: Array in [[MapNode.Type.TREASURE, &"treasure"], [MapNode.Type.MERCHANT, &"merchant"], [MapNode.Type.REST, &"rest"], [MapNode.Type.EXTRACTION, &"extraction"]]:
		for n in _main.run.map.nodes:
			if n.type == entry[0]:
				_main.run.current_node = n.id
				_main.run.gold = 90
				if entry[1] == &"rest":
					_main.run.health = 55.0
				_main.show_node(entry[1])
				await _frames(3)
				await _shot("04_room_%s" % entry[1])
				break
	_main.run.stacks = {&"quickcast": 1, &"split_bolt": 1, &"vitality": 2}
	_main.show_node(&"train")
	await _frames(3)
	await _shot("04_room_train")
	_main.run.stacks = {}
	_main.run.current_node = -1
	_main.current_event = _main.run.expedition.events[0]
	_main.show_node(&"event")
	await _frames(3)
	await _shot("04_room_event")

	# Archer and brute telegraphs.
	_main.debug_fight(2)
	_protect()
	if await _wait_for_state(&"archer", "windup", 20.0):
		await _seconds(0.5)
		await _shot("05_archer_aim_telegraph")
	_main.debug_fight(3)
	_protect()
	if await _wait_for_state(&"brute", "windup", 25.0):
		await _seconds(0.6)
		await _shot("06_brute_charge_lane")
	_main.encounter.elapsed = _main.encounter.data.duration
	await _seconds(0.3)
	await _shot("07_reward_screen")
	_main.choose_upgrade(0)
	await _frames(5)

	# Boss: every attack telegraph.
	_main.debug_fight(_main.run.expedition.combat_pool.size() + 1)
	_protect()
	await _seconds(3.0)
	await _shot("08_boss_intro")
	var king := _main.encounter.boss.controller as GoblinKingController
	for attack: int in [GoblinKingController.Attack.CHARGE, GoblinKingController.Attack.VOLLEY, GoblinKingController.Attack.SLAM, GoblinKingController.Attack.SUMMON]:
		await _wait_until(func() -> bool: return king.phase == GoblinKingController.Phase.MOVE and _main.encounter.boss.is_on_screen(king.cfg.attack_screen_margin), 10.0)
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
	var boss := _main.encounter.boss
	boss.health.take_damage(boss.health.current - boss.health.max_health * 0.45)
	await _wait_until(func() -> bool: return king.phase == GoblinKingController.Phase.ROAR, 15.0)
	await _seconds(0.3)
	await _shot("10_boss_phase2_roar")
	await _wait_until(func() -> bool: return king.stage == 2 and king.phase == GoblinKingController.Phase.MOVE, 5.0)
	king.start_attack(GoblinKingController.Attack.SLAM)
	await _seconds(king._windup_time * 0.6)
	await _shot("11_boss_phase2_slam")
	_main.run.xp = 320  # enough for a level-up line on the settlement screen
	boss.take_hit(100000.0)
	await _frames(5)
	await _shot("12_settlement_victory")
	_main.choose_option(0)
	await _frames(3)
	_main.town.show_tab("history")
	await _frames(3)
	await _shot("13_town_history")
	_remove_save()
	print("Screenshots written to %s" % ProjectSettings.globalize_path(_out_dir))
	quit(0)


func _launch() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameFlow
	_main.save_path = SAVE_PATH
	root.add_child(_main)
	await _frames(10)


func _remove_save() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SAVE_PATH + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + suffix))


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
	for i in roundi(timeout * 60.0):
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
	root.get_texture().get_image().save_png(_out_dir.path_join(name + ".png"))
	print("saved ", name)
