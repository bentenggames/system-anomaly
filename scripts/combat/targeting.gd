class_name Targeting
extends RefCounted
## Target selection shared by player weapons.


## Index of the nearest position within max_range, or -1 if none.
## Exact distance ties go to the smaller tie_key (spawn order), so the result
## depends only on positions and keys, never on node order or frame timing.
static func nearest_index(origin: Vector2, positions: PackedVector2Array, tie_keys: PackedInt64Array, max_range: float) -> int:
	var best := -1
	var best_sq := INF
	var range_sq := max_range * max_range
	for i in positions.size():
		var d_sq := origin.distance_squared_to(positions[i])
		if d_sq > range_sq:
			continue
		if best == -1 or d_sq < best_sq or (d_sq == best_sq and tie_keys[i] < tie_keys[best]):
			best = i
			best_sq = d_sq
	return best


## Nearest targetable enemy within max_range, or null.
static func find_nearest_enemy(origin: Vector2, candidates: Array[Node], max_range: float) -> Enemy:
	var enemies: Array[Enemy] = []
	var positions := PackedVector2Array()
	var keys := PackedInt64Array()
	for node in candidates:
		var enemy := node as Enemy
		if enemy == null or not enemy.is_targetable():
			continue
		enemies.append(enemy)
		positions.append(enemy.global_position)
		keys.append(enemy.spawn_index)
	var index := nearest_index(origin, positions, keys, max_range)
	return enemies[index] if index >= 0 else null


## Up to `count` targetable enemies within max_range, nearest first (ties: spawn order).
static func nearest_enemies(origin: Vector2, candidates: Array[Node], max_range: float, count: int) -> Array[Enemy]:
	var found: Array[Enemy] = []
	var range_sq := max_range * max_range
	for node in candidates:
		var enemy := node as Enemy
		if enemy != null and enemy.is_targetable() and origin.distance_squared_to(enemy.global_position) <= range_sq:
			found.append(enemy)
	found.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		var da := origin.distance_squared_to(a.global_position)
		var db := origin.distance_squared_to(b.global_position)
		return da < db or (da == db and a.spawn_index < b.spawn_index))
	return found.slice(0, count)
