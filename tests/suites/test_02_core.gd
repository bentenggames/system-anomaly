extends TestSuite
## Pure logic: stats, cooldowns, health, targeting, movement maths, formatting.


func test_stat_sheet_formula() -> void:
	var sheet := StatSheet.new()
	sheet.set_base(&"damage", 10.0)
	check_near(sheet.get_value(&"damage"), 10.0, 0.0001, "base only")
	sheet.add_flat(&"damage", 2.0)
	sheet.add_percent(&"damage", 0.2)
	check_near(sheet.get_value(&"damage"), 14.4, 0.0001, "(10 + 2) * 1.2")
	sheet.add_percent(&"damage", 0.3)
	check_near(sheet.get_value(&"damage"), 18.0, 0.0001, "percent bonuses add before multiplying")
	sheet.clear_modifiers()
	check_near(sheet.get_value(&"damage"), 10.0, 0.0001, "clear_modifiers restores base")
	check_near(sheet.get_value(&"unknown"), 0.0, 0.0001, "unknown stat is 0")


func test_stat_sheet_limits_cap_speed() -> void:
	var sheet := StatSheet.new()
	sheet.set_base(StatSheet.MOVE_SPEED, 200.0)
	sheet.set_limits(StatSheet.MOVE_SPEED, 0.0, 320.0)
	sheet.add_percent(StatSheet.MOVE_SPEED, 1.0)
	check_near(sheet.get_value(StatSheet.MOVE_SPEED), 320.0, 0.0001, "move speed is capped")


func test_cooldown_is_tick_rate_independent() -> void:
	for hz: int in [30, 60, 144]:
		var cd := Cooldown.new(3.0)
		cd.start()
		var t := 0.0
		var dt := 1.0 / hz
		while not cd.is_ready():
			cd.tick(dt)
			t += dt
		check_near(t, 3.0, dt + 0.0001, "cooldown at %d Hz" % hz)
	var cd2 := Cooldown.new(8.0)
	cd2.start()
	check_near(cd2.ratio_remaining(), 1.0, 0.0001, "full ratio after start")
	cd2.tick(4.0)
	check_near(cd2.ratio_remaining(), 0.5, 0.0001, "half ratio")
	cd2.tick(100.0)
	check(cd2.is_ready() and cd2.remaining == 0.0, "never negative")


func test_health_clamps_and_dies_once() -> void:
	var health := HealthComponent.new()
	var deaths := [0]
	health.died.connect(func() -> void: deaths[0] += 1)
	health.setup(100.0)
	check_near(health.take_damage(30.0), 30.0, 0.0001, "applied damage")
	check_near(health.heal(500.0), 30.0, 0.0001, "heal clamps to max")
	check_near(health.current, 100.0, 0.0001, "back to full")
	check_near(health.take_damage(250.0), 100.0, 0.0001, "overkill reports remaining health only")
	check_near(health.current, 0.0, 0.0001, "health clamped at 0")
	check_near(health.take_damage(10.0), 0.0, 0.0001, "no damage after death")
	check_near(health.heal(10.0), 0.0, 0.0001, "no healing after death")
	check_eq(deaths[0], 1, "died emitted exactly once")
	check_near(health.take_damage(-5.0), 0.0, 0.0001, "negative damage ignored")
	health.free()


func test_targeting_picks_nearest_in_range() -> void:
	var positions := PackedVector2Array([Vector2(300, 0), Vector2(100, 0), Vector2(500, 0)])
	var keys := PackedInt64Array([1, 2, 3])
	check_eq(Targeting.nearest_index(Vector2.ZERO, positions, keys, 420.0), 1, "nearest")
	check_eq(Targeting.nearest_index(Vector2.ZERO, positions, keys, 50.0), -1, "nothing in range")
	check_eq(Targeting.nearest_index(Vector2(480, 0), positions, keys, 420.0), 2, "nearest from another origin")


func test_targeting_tie_break_is_stable() -> void:
	# Equidistant candidates: lowest spawn key must win regardless of order.
	var a := PackedVector2Array([Vector2(100, 0), Vector2(-100, 0), Vector2(0, 100)])
	check_eq(Targeting.nearest_index(Vector2.ZERO, a, PackedInt64Array([7, 3, 5]), 420.0), 1, "lowest key wins")
	var b := PackedVector2Array([Vector2(0, 100), Vector2(100, 0), Vector2(-100, 0)])
	check_eq(Targeting.nearest_index(Vector2.ZERO, b, PackedInt64Array([5, 7, 3]), 420.0), 2, "same winner after reordering")


func test_movement_velocity_step() -> void:
	var v := Player.compute_velocity(Vector2.ZERO, Vector2(1, 1).normalized(), 200.0, 2400.0, 3200.0, 1.0)
	check_near(v.length(), 200.0, 0.001, "diagonal reaches the same top speed")
	v = Player.compute_velocity(Vector2(200, 0), Vector2.ZERO, 200.0, 2400.0, 3200.0, 1.0 / 60.0)
	check_near(v.x, 200.0 - 3200.0 / 60.0, 0.001, "deceleration per step")


func test_movement_integration_is_tick_rate_independent() -> void:
	var distances: Array[float] = []
	for hz: int in [30, 60, 144]:
		var dt := 1.0 / hz
		var v := Vector2.ZERO
		var p := Vector2.ZERO
		for i in hz:  # 1 s holding right
			v = Player.compute_velocity(v, Vector2.RIGHT, 200.0, 2400.0, 3200.0, dt)
			p += v * dt
		for i in hz / 2:  # 0.5 s released
			v = Player.compute_velocity(v, Vector2.ZERO, 200.0, 2400.0, 3200.0, dt)
			p += v * dt
		distances.append(p.x)
	check(absf(distances[0] - distances[2]) < 4.0, "30 Hz vs 144 Hz distance differ by < 4 px (%s)" % [distances])


func test_aim_prediction_leads_moving_target() -> void:
	var aim := AutoWeapon.predict_aim_point(Vector2.ZERO, Vector2(280, 0), Vector2(0, 100), 560.0)
	check_near(aim.x, 280.0, 0.001, "lead keeps x")
	check_near(aim.y, 50.0, 0.001, "lead by 0.5 s of travel")


func test_time_formatting() -> void:
	check_eq(Hud.format_time(60.0), "1:00", "one minute")
	check_eq(Hud.format_time(59.0), "0:59", "59 s")
	check_eq(Hud.format_time(0.0), "0:00", "zero")
	check_eq(Hud.format_time(-3.0), "0:00", "negative clamps")
