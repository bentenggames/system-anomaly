extends TestSuite
## Player movement, dash, invulnerability, contact damage cooldown and death.


func test_moves_at_configured_speed() -> void:
	var box := CombatSandbox.create(self)
	Input.action_press(&"move_right")
	await simulate(1.0)
	# 200 px/s minus the short acceleration ramp (~7 px at 2400 px/s^2).
	check_near(box.player.global_position.x, 193.0, 4.0, "1 s of movement to the right")
	check_near(box.player.global_position.y, 0.0, 0.01, "no vertical drift")


func test_diagonal_movement_is_normalized() -> void:
	var box := CombatSandbox.create(self)
	Input.action_press(&"move_right")
	Input.action_press(&"move_down")
	await simulate(1.0)
	var p := box.player.global_position
	check_near(p.length(), 193.0, 4.0, "diagonal covers the same distance as straight movement")
	check_near(p.x, p.y, 0.01, "45 degree direction")


func test_movement_consistent_across_tick_rates() -> void:
	var results: Array[float] = []
	for hz: int in [30, 60, 120]:
		Engine.physics_ticks_per_second = hz
		var box := CombatSandbox.create(self)
		Input.action_press(&"move_right")
		await simulate(0.75)
		Input.action_release(&"move_right")
		await simulate(0.5)
		results.append(box.player.global_position.x)
		box.queue_free()
		await tree.process_frame
	check(absf(results[0] - results[2]) < 4.0 and absf(results[1] - results[2]) < 4.0, "distance at 30/60/120 Hz: %s" % [results])


func test_dash_moves_and_grants_invulnerability() -> void:
	var box := CombatSandbox.create(self)
	var dashes := [0]
	box.player.dashed.connect(func(_dir: Vector2) -> void: dashes[0] += 1)
	box.player.request_dash()
	await physics_frames(2)
	check(box.player.is_dashing(), "dashing right after the request")
	check(box.player.is_invulnerable(), "invulnerable during the dash")
	await simulate(0.5)
	check(not box.player.is_invulnerable(), "invulnerability ends")
	var x := box.player.global_position.x
	# 900 px/s * 0.14 s = 126 px, plus a short slide at run speed.
	check_near(x, 133.0, 6.0, "dash distance toward facing direction")
	check_eq(dashes[0], 1, "one dash")


func test_dash_cooldown_and_input_buffer() -> void:
	var box := CombatSandbox.create(self)
	box.player.request_dash()
	await simulate(0.5)
	var after_first := box.player.global_position.x
	box.player.request_dash()  # on cooldown: buffered for 0.12 s, then dropped
	await simulate(0.5)
	check_near(box.player.global_position.x, after_first, 0.5, "no dash while on cooldown")
	check(not box.player.dash_cooldown.is_ready(), "cooldown still running at 1.0 s")
	await simulate(1.92)  # t = 2.92 s; cooldown ends at ~3.0 s
	box.player.request_dash()  # pressed slightly early: the buffer should carry it
	await simulate(0.3)
	check(box.player.global_position.x > after_first + 100.0, "buffered dash fired when the cooldown ended")


func test_dash_distance_consistent_across_tick_rates() -> void:
	var results: Array[float] = []
	for hz: int in [30, 60, 120]:
		Engine.physics_ticks_per_second = hz
		var box := CombatSandbox.create(self)
		box.player.request_dash()
		await simulate(0.6)
		results.append(box.player.global_position.x)
		box.queue_free()
		await tree.process_frame
	check(absf(results[0] - results[2]) < 3.0 and absf(results[1] - results[2]) < 3.0, "dash distance at 30/60/120 Hz: %s" % [results])


func test_contact_damage_uses_cooldown() -> void:
	var box := CombatSandbox.create(self)
	box.player.auto_weapon.set_physics_process(false)  # keep the enemy alive
	var hits := [0]
	box.player.damaged.connect(func(_amount: float) -> void: hits[0] += 1)
	box.spawn_enemy(Vector2(4, 0), true, true)
	await simulate(0.3)
	check_near(box.player.health.current, 90.0, 0.01, "one hit in the first 0.3 s, not one per frame")
	await simulate(0.7)
	check_near(box.player.health.current, 80.0, 0.01, "second hit after the 0.6 s hurt cooldown")
	check_eq(hits[0], 2, "two damage events in 1 s")


func test_spawning_enemy_deals_no_damage() -> void:
	var box := CombatSandbox.create(self)
	box.spawn_enemy(Vector2(4, 0), false, true)  # still in its telegraph
	await simulate(0.4)
	check_near(box.player.health.current, 100.0, 0.01, "telegraphed spawn is harmless")


func test_dash_through_enemy_avoids_damage() -> void:
	var box := CombatSandbox.create(self)
	box.player.auto_weapon.set_physics_process(false)
	box.spawn_enemy(Vector2(4, 0), true, true)
	box.player.request_dash()
	await simulate(0.3)
	check_near(box.player.health.current, 100.0, 0.01, "dash i-frames prevent contact damage")


func test_death_resolves_once_and_health_clamps() -> void:
	var box := CombatSandbox.create(self)
	var deaths := [0]
	box.player.died.connect(func() -> void: deaths[0] += 1)
	box.player.take_damage(1000.0)
	box.player.take_damage(1000.0)
	box.player.health.take_damage(50.0)
	await simulate(0.2)
	check_eq(deaths[0], 1, "died emitted once")
	check_near(box.player.health.current, 0.0, 0.001, "health clamped at 0")
	check(box.player.is_dead() and not box.player.can_attack(), "dead player cannot act")
	box.player.request_dash()
	await simulate(0.2)
	check_near(box.player.global_position.x, 0.0, 0.001, "dead player cannot dash")
