class_name EnemySpawner
extends RefCounted
## Decides when, how many, which and where enemies spawn. Pure logic with a seeded RNG
## (no nodes), so it is deterministic and unit-testable.

## Random placement attempts before falling back to the farthest arena corner.
const PLACEMENT_ATTEMPTS := 16

var data: EncounterData
var rng := RandomNumberGenerator.new()
var _timer: float = 0.0
var _initial_done: bool = false


func _init(p_data: EncounterData, p_seed: int) -> void:
	data = p_data
	rng.seed = p_seed


## 0 at the start of the encounter, 1 at the end.
func ramp(elapsed: float) -> float:
	if data.duration <= 0.0:
		return 1.0
	return clampf(elapsed / data.duration, 0.0, 1.0)


func current_interval(elapsed: float) -> float:
	return maxf(lerpf(data.spawn_interval_start, data.spawn_interval_end, ramp(elapsed)), 0.05)


func current_batch_size(elapsed: float) -> int:
	return maxi(roundi(lerpf(data.batch_size_start, data.batch_size_end, ramp(elapsed))), 1)


func current_max_alive(elapsed: float) -> int:
	return roundi(lerpf(data.max_alive_start, data.max_alive_end, ramp(elapsed)))


## Returns how many enemies to spawn this step. `alive` includes spawning enemies.
## Rooms without a spawn table (boss rooms) never spawn on a timer.
func update(delta: float, elapsed: float, alive: int) -> int:
	if data.spawn_table.is_empty():
		return 0
	var room := maxi(current_max_alive(elapsed) - alive, 0)
	if not _initial_done:
		_initial_done = true
		return mini(data.initial_enemies, room)
	_timer += delta
	var interval := current_interval(elapsed)
	if _timer < interval:
		return 0
	if room == 0:
		_timer = interval  # wait at the cap and spawn as soon as there is room
		return 0
	_timer -= interval
	return mini(current_batch_size(elapsed), room)


## Weighted pick among spawn-table entries that are unlocked at `elapsed` and below
## their own alive cap (alive_by_id: enemy id -> count). Null if none qualify.
func pick_enemy_type(elapsed: float = 0.0, alive_by_id: Dictionary = {}) -> EnemyData:
	var options: Array[SpawnEntry] = []
	var total := 0.0
	for entry in data.spawn_table:
		if entry.enemy == null or entry.weight <= 0.0 or elapsed < entry.unlock_time:
			continue
		if entry.max_alive > 0 and int(alive_by_id.get(entry.enemy.id, 0)) >= entry.max_alive:
			continue
		options.append(entry)
		total += entry.weight
	if options.is_empty():
		return null
	var roll := rng.randf() * total
	for entry in options:
		roll -= entry.weight
		if roll <= 0.0:
			return entry.enemy
	return options[options.size() - 1].enemy


## Random point inside the arena (minus margin) at least min_spawn_distance from `avoid`.
func pick_spawn_position(play_rect: Rect2, avoid: Vector2) -> Vector2:
	var area := play_rect.grow(-data.spawn_margin)
	var min_sq := data.min_spawn_distance * data.min_spawn_distance
	for i in PLACEMENT_ATTEMPTS:
		var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if p.distance_squared_to(avoid) >= min_sq:
			return p
	return farthest_corner(area, avoid)


## The farthest corner is always at least half the area's diagonal away, which data
## validation requires to exceed min_spawn_distance.
static func farthest_corner(area: Rect2, point: Vector2) -> Vector2:
	var corners: Array[Vector2] = [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
	var best := corners[0]
	for c in corners:
		if c.distance_squared_to(point) > best.distance_squared_to(point):
			best = c
	return best
