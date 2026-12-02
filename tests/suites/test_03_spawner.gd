extends TestSuite
## Spawn timing, ramp, caps, determinism and safe placement.

var data: EncounterData


func before_each() -> void:
	data = (load("res://data/encounters/room_1_goblin_warren.tres") as EncounterData).duplicate()


func test_first_update_spawns_initial_enemies() -> void:
	var spawner := EnemySpawner.new(data, 1)
	check_eq(spawner.update(1.0 / 60.0, 0.0, 0), data.initial_enemies, "initial batch")
	check_eq(spawner.update(1.0 / 60.0, 0.0, 3), 0, "nothing again until the interval passes")


func test_ramp_increases_pressure() -> void:
	var spawner := EnemySpawner.new(data, 1)
	check(spawner.current_interval(0.0) > spawner.current_interval(data.duration), "interval shrinks")
	check(spawner.current_batch_size(0.0) <= spawner.current_batch_size(data.duration), "batch grows")
	check(spawner.current_max_alive(0.0) < spawner.current_max_alive(data.duration), "cap grows")
	check_eq(spawner.current_max_alive(data.duration * 5.0), data.max_alive_end, "ramp clamps after the end")


func test_spawns_respect_alive_cap() -> void:
	var spawner := EnemySpawner.new(data, 3)
	var alive := 0
	var dt := 1.0 / 60.0
	var t := 0.0
	var max_seen := 0
	while t < data.duration:
		t += dt
		alive += spawner.update(dt, t, alive)
		max_seen = maxi(max_seen, alive)
		check(alive <= spawner.current_max_alive(t), "alive %d exceeds cap at %.2fs" % [alive, t])
		if checks > 50 and not failures.is_empty():
			return
	check_eq(max_seen, data.max_alive_end, "with no kills the cap is eventually reached")


func test_same_seed_same_spawns() -> void:
	var a := EnemySpawner.new(data, 42)
	var b := EnemySpawner.new(data, 42)
	var rect := Rect2(Vector2.ZERO, data.arena_size)
	for i in 200:
		var t := i * 0.25
		check_eq(a.update(0.25, t, i % 10), b.update(0.25, t, i % 10), "count %d" % i)
		check_eq(a.pick_spawn_position(rect, Vector2(800, 500)), b.pick_spawn_position(rect, Vector2(800, 500)), "position %d" % i)


func test_spawn_position_never_near_player() -> void:
	var spawner := EnemySpawner.new(data, 7)
	var rect := Rect2(Vector2.ZERO, data.arena_size)
	var inner := rect.grow(-data.spawn_margin)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var bad := 0
	for i in 2000:
		var player := Vector2(rng.randf_range(0.0, rect.size.x), rng.randf_range(0.0, rect.size.y))
		var p := spawner.pick_spawn_position(rect, player)
		if p.distance_to(player) < data.min_spawn_distance or not inner.grow(0.01).has_point(p):
			bad += 1
	check_eq(bad, 0, "spawns too close to the player or outside the arena")


func test_farthest_corner_fallback() -> void:
	var area := Rect2(0, 0, 100, 50)
	check_eq(EnemySpawner.farthest_corner(area, Vector2(10, 10)), Vector2(100, 50), "opposite corner")
	check_eq(EnemySpawner.farthest_corner(area, Vector2(90, 45)), Vector2(0, 0), "origin corner")
