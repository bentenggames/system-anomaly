extends TestSuite
## Magic Bolt targeting and fire rate, projectiles, Arcane Burst, XP pickups.


func test_auto_weapon_kills_enemy_in_range() -> void:
	var box := CombatSandbox.create(self)
	var enemy := box.spawn_enemy(Vector2(200, 0))
	var deaths := [0]
	enemy.died.connect(func(_e: Enemy) -> void: deaths[0] += 1)
	await simulate(2.0)
	check_eq(deaths[0], 1, "two bolts kill a 20 HP chaser")
	check(not is_instance_valid(enemy), "dead enemy freed")


func test_no_fire_without_target_in_range() -> void:
	var box := CombatSandbox.create(self)
	var shots := [0]
	box.player.auto_weapon.fired.connect(func(_d: Vector2) -> void: shots[0] += 1)
	box.spawn_enemy(Vector2(600, 0))  # beyond the 420 px range
	box.spawn_enemy(Vector2(0, 100), false)  # in range but still spawning
	await simulate(0.6)
	check_eq(shots[0], 0, "no shots at out-of-range or untargetable enemies")


func test_targets_nearest_enemy() -> void:
	var box := CombatSandbox.create(self)
	var directions: Array[Vector2] = []
	box.player.auto_weapon.fired.connect(func(d: Vector2) -> void: directions.append(d))
	box.spawn_enemy(Vector2(300, 0))
	box.spawn_enemy(Vector2(0, 150))
	await simulate(0.1)
	if check_eq(directions.size(), 1, "one shot"):
		check(directions[0].dot(Vector2.DOWN) > 0.99, "first shot goes to the nearer enemy, got %s" % directions[0])


func test_fire_rate_consistent_across_tick_rates() -> void:
	var counts: Array[int] = []
	for hz: int in [30, 60, 120]:
		Engine.physics_ticks_per_second = hz
		var box := CombatSandbox.create(self)
		var tank := CombatSandbox.chaser_data()
		tank.max_health = 100000.0
		tank.knockback_resistance = 1.0
		box.spawn_enemy(Vector2(300, 0), true, false, tank)
		var shots := [0]
		box.player.auto_weapon.fired.connect(func(_d: Vector2) -> void: shots[0] += 1)
		await simulate(3.9)
		counts.append(shots[0])
		box.queue_free()
		await tree.process_frame
	check_eq(counts, [5, 5, 5], "shots in 3.9 s at 30/60/120 Hz (0.8 s interval, first shot immediate)")


func test_projectile_stops_at_first_enemy() -> void:
	var box := CombatSandbox.create(self)
	var front := box.spawn_enemy(Vector2(150, 0))
	var back := box.spawn_enemy(Vector2(200, 0))
	await simulate(0.5)
	check_near(front.health.current, 10.0, 0.01, "front enemy hit once")
	check_near(back.health.current, 20.0, 0.01, "bolt does not pierce by default")


func test_spawned_body_has_no_phantom_at_origin() -> void:
	# Regression: bodies added to the tree before being positioned existed at the
	# parent's origin for one physics step and could be hit there.
	var box := CombatSandbox.create(self)
	box.player.auto_weapon.set_physics_process(false)
	var far := box.spawn_enemy(Vector2(300, 0))
	var weapon := box.player.weapon_data
	var bolt := weapon.projectile_scene.instantiate() as Projectile
	bolt.setup(Vector2.LEFT, 10.0, weapon)
	NodeUtils.add_at(box.projectiles, bolt, Vector2(4, 0))
	await physics_frames(3)
	check_near(far.health.current, 20.0, 0.01, "bolt near the origin must not hit an enemy spawned far away")


func test_burst_hits_enemies_in_radius_only() -> void:
	var box := CombatSandbox.create(self)
	box.player.auto_weapon.set_physics_process(false)
	var center := Vector2(200, 0)
	var inside := box.spawn_enemy(center)
	var edge := box.spawn_enemy(center + Vector2(90.0 + 13.0 - 1.0, 0))  # body overlaps the edge
	var outside := box.spawn_enemy(center + Vector2(0, 90.0 + 13.0 + 5.0))
	var spawning := box.spawn_enemy(center + Vector2(0, -40), false)
	var ability := box.player.active_ability
	check(ability.try_activate(center), "burst fires when ready")
	check(inside.health.is_dead(), "enemy at the centre dies (40 dmg)")
	check(edge.health.is_dead(), "enemy overlapping the edge is hit")
	check_near(outside.health.current, 20.0, 0.01, "enemy outside the radius is untouched")
	check_near(spawning.health.current, 20.0, 0.01, "spawning enemy cannot be hit")
	check(not ability.try_activate(center), "second cast blocked by cooldown")
	await simulate(7.9)
	check(not ability.try_activate(center), "still on cooldown at 7.9 s")
	await simulate(0.15)
	check(ability.try_activate(center), "ready again after 8 s")


func test_burst_clamps_to_cast_range() -> void:
	var box := CombatSandbox.create(self)
	var centers: Array[Vector2] = []
	box.player.active_ability.activated.connect(func(c: Vector2, _h: int) -> void: centers.append(c))
	box.player.active_ability.try_activate(Vector2(1000, 0))
	if check_eq(centers.size(), 1, "activated once"):
		check_near(centers[0].x, 320.0, 0.01, "centre clamped to 320 px cast range")


func test_xp_orb_pickup() -> void:
	var box := CombatSandbox.create(self)
	var orb_scene := load("res://scenes/pickups/xp_orb.tscn") as PackedScene
	var near := orb_scene.instantiate() as XpOrb
	var far := orb_scene.instantiate() as XpOrb
	near.setup(2, box.player)
	far.setup(3, box.player)
	box.add_child(near)
	box.add_child(far)
	near.global_position = Vector2(90, 0)  # inside the 110 px pickup radius
	far.global_position = Vector2(400, 0)
	var collected: Array[int] = []
	near.collected.connect(func(_o: XpOrb, v: int) -> void: collected.append(v))
	far.collected.connect(func(_o: XpOrb, v: int) -> void: collected.append(v))
	await simulate(1.0)
	check_eq(collected, [2], "only the nearby orb is collected, exactly once")
	check(is_instance_valid(far) and not far.is_collected(), "far orb waits on the floor")
