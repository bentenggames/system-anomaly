extends TestSuite
## Goblin Archer and Goblin Brute behaviour: each demands a different response.


func _box() -> CombatSandbox:
	var box := CombatSandbox.create(self)
	box.player.auto_weapon.set_physics_process(false)  # keep enemies alive for the test
	return box


func _wait_for(enemy: Enemy, state: String, timeout: float) -> bool:
	for i in roundi(timeout * Engine.physics_ticks_per_second):
		if is_instance_valid(enemy) and enemy.controller.state_name() == state:
			return true
		await tree.physics_frame
	return false


func test_archer_keeps_its_distance() -> void:
	var box := _box()
	var archer := box.spawn_enemy(Vector2(120, 0), true, true, CombatSandbox.archer_data())
	var cfg := archer.data.behavior as ArcherBehaviorData
	await simulate(1.5)
	check(archer.global_position.length() > 180.0, "archer backs away from a close player (%.0f px)" % archer.global_position.length())
	var far := box.spawn_enemy(Vector2(0, -600), true, true, CombatSandbox.archer_data())
	var start := far.global_position.length()
	await simulate(1.0)
	check(far.global_position.length() < start - 40.0, "archer approaches a distant player")
	check(cfg.min_range < cfg.max_range, "preferred band is valid")


func test_archer_telegraphs_before_every_shot() -> void:
	var box := _box()
	var archer := box.spawn_enemy(Vector2(300, 0), true, true, CombatSandbox.archer_data())
	var cfg := archer.data.behavior as ArcherBehaviorData
	var windup_started := -1
	var first_arrow := -1
	for frame in roundi(4.0 * 60):
		if windup_started < 0 and archer.controller.state_name() == "windup":
			windup_started = frame
			check(not archer.controller.get_danger_zones().is_empty(), "windup exposes the aim line as a danger zone")
		if first_arrow < 0 and tree.get_nodes_in_group(&"enemy_projectiles").size() > 0:
			first_arrow = frame
			break
		await tree.physics_frame
	check(windup_started >= 0 and first_arrow >= 0, "archer wound up and fired within 4 s")
	check(first_arrow - windup_started >= roundi(cfg.windup * 60) - 1, "arrow only after the full windup (%d frames)" % (first_arrow - windup_started))


func test_standing_in_the_aim_line_gets_hit() -> void:
	var box := _box()
	box.spawn_enemy(Vector2(300, 0), true, true, CombatSandbox.archer_data())
	await simulate(4.0)
	check(box.player.health.current < 100.0, "a stationary player is hit by the arrow")


func test_sidestep_after_aim_lock_dodges_the_arrow() -> void:
	var box := _box()
	var archer := box.spawn_enemy(Vector2(300, 0), true, true, CombatSandbox.archer_data())
	var controller := archer.controller as ArcherController
	for i in 240:
		if controller.is_aim_locked():
			break
		await tree.physics_frame
	check(controller.is_aim_locked(), "aim locked")
	Input.action_press(&"move_down")
	await simulate(0.6)
	Input.action_release(&"move_down")
	await simulate(1.5)
	check_near(box.player.health.current, 100.0, 0.01, "moving out of the locked aim line dodges")


func test_dash_passes_through_arrow() -> void:
	var box := _box()
	box.context.fire_projectile(Vector2(70, 0), Vector2.LEFT, 270.0, 8.0, 600.0, 5.0, &"arrow")
	box.player.request_dash()  # dashes right, into the arrow, invulnerable
	await simulate(0.6)
	check_near(box.player.health.current, 100.0, 0.01, "dash i-frames pass through arrows")


func test_archer_never_attacks_from_offscreen() -> void:
	var box := _box()
	# In range (420 < 460) but below the visible area (half height 360 - margin).
	var archer := box.spawn_enemy(Vector2(0, 420), true, false, CombatSandbox.archer_data())
	archer.target = box.player
	(archer.controller as ArcherController).cooldown_left = 0.0
	var wound_up := false
	for i in 120:
		archer.global_position = Vector2(0, 420)  # pin it offscreen
		if archer.controller.state_name() == "windup":
			wound_up = true
		await tree.physics_frame
	check(not wound_up, "no windup while offscreen")


func test_brute_windup_charge_then_vulnerable_daze() -> void:
	var box := _box()
	box.player.debug_invulnerable = true
	var brute := box.spawn_enemy(Vector2(250, 0), true, true, CombatSandbox.brute_data())
	var cfg := brute.data.behavior as BruteBehaviorData
	check(await _wait_for(brute, "windup", 3.0), "brute winds up when the player is in range")
	check(not brute.controller.get_danger_zones().is_empty(), "the charge lane is a danger zone during windup")
	check(not brute.is_vulnerable(), "not vulnerable while winding up")
	check(await _wait_for(brute, "charge", cfg.windup + 0.1), "then charges")
	check(await _wait_for(brute, "recover", 2.0), "then is dazed")
	check(brute.is_vulnerable(), "dazed brute is vulnerable")
	check(not brute.can_deal_contact_damage(), "dazed brute is harmless to touch")
	var before := brute.health.current
	brute.take_hit(10.0)
	check_near(before - brute.health.current, 10.0 * brute.data.vulnerable_damage_multiplier, 0.01, "bonus damage while dazed")


func test_brute_charge_hits_hard_unless_you_sidestep() -> void:
	var box := _box()
	var brute := box.spawn_enemy(Vector2(250, 0), true, true, CombatSandbox.brute_data())
	var cfg := brute.data.behavior as BruteBehaviorData
	await _wait_for(brute, "recover", 4.0)
	check_near(box.player.health.current, 100.0 - cfg.charge_damage, 0.01, "standing in the lane takes the charge damage")

	var box2 := _box()
	var brute2 := box2.spawn_enemy(Vector2(-250, 300), true, true, CombatSandbox.brute_data())
	var controller := brute2.controller as BruteController
	for i in 240:
		if controller.is_aim_locked():
			break
		await tree.physics_frame
	check(controller.is_aim_locked(), "lane locked")
	Input.action_press(&"move_up")
	await simulate(0.5)
	Input.action_release(&"move_up")
	check(await _wait_for(brute2, "recover", 2.0), "brute finished its charge")
	check_near(box2.player.health.current, 100.0, 0.01, "sidestepping the locked lane avoids the charge")


func test_brute_charging_into_a_wall_is_stunned_longer() -> void:
	var box := _box()
	box.player.debug_invulnerable = true
	box.add_wall(Rect2(300, -400, 64, 800))
	var brute := box.spawn_enemy(Vector2(-60, 0), true, true, CombatSandbox.brute_data())
	box.player.global_position = Vector2(150, 0)
	var cfg := brute.data.behavior as BruteBehaviorData
	check(await _wait_for(brute, "recover", 4.0), "charge ended")
	check((brute.controller as BruteController).hit_wall, "charge stopped against the wall")
	await simulate(cfg.recovery + 0.2)
	check_eq(brute.controller.state_name(), "recover", "still stunned after a normal recovery time")


func test_goblin_chaser_unchanged() -> void:
	var box := _box()
	var goblin := box.spawn_enemy(Vector2(200, 0), true, true)
	await simulate(1.0)
	check(goblin.global_position.x < 150.0, "goblins still chase")
	check_eq(goblin.controller.state_name(), "chase", "plain chaser controller")
