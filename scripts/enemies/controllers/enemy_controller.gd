class_name EnemyController
extends RefCounted
## Per-enemy behaviour state, created by EnemyBehaviorData.create_controller().
## The base class is the plain chaser (Goblin): walk at the target, hurt on contact.
## Subclasses add explicit windup / attack / recovery phases.
##
## Telegraphs are drawn in world coordinates by the enemy's AttackTelegraph node
## (above effects) via draw_telegraph(), and described for tests and the bot by
## get_danger_zones(): {"shape": "circle", "center", "radius"} or
## {"shape": "segment", "a", "b", "half_width"}.

const DANGER := Color("ff4a3d")
const DANGER_LOCKED := Color("ff2a1a")
const SAFE := Color("7be07b")
const DAZED := Color("ffd54a")

var enemy: Enemy


func setup(p_enemy: Enemy) -> void:
	enemy = p_enemy


func physics_update(delta: float) -> void:
	enemy.chase(enemy.move_speed, delta)


func is_vulnerable() -> bool:
	return false


## Contact damage right now (0 = touching is safe).
func contact_damage() -> float:
	return enemy.data.contact_damage


## Multiplier for incoming knockback.
func knockback_scale() -> float:
	return 1.0 - enemy.data.knockback_resistance


## True while draw_telegraph() has something to show.
func is_telegraphing() -> bool:
	return false


func draw_telegraph(_canvas: CanvasItem) -> void:
	pass


func get_danger_zones() -> Array[Dictionary]:
	return []


## Short state label for debugging and tests.
func state_name() -> String:
	return "chase"


static func segment_zone(a: Vector2, b: Vector2, half_width: float) -> Dictionary:
	return {"shape": "segment", "a": a, "b": b, "half_width": half_width}


static func circle_zone(center: Vector2, radius: float) -> Dictionary:
	return {"shape": "circle", "center": center, "radius": radius}


## True if `point` (with `radius`) touches the zone.
static func zone_contains(zone: Dictionary, point: Vector2, radius: float = 0.0) -> bool:
	if zone["shape"] == "circle":
		return point.distance_to(zone["center"]) <= float(zone["radius"]) + radius
	var closest := Geometry2D.get_closest_point_to_segment(point, zone["a"], zone["b"])
	return point.distance_to(closest) <= float(zone["half_width"]) + radius


## Lane telegraph shared by charging enemies: filled as the windup progresses.
static func draw_lane(canvas: CanvasItem, from: Vector2, dir: Vector2, length: float, half_width: float, progress: float, locked: bool) -> void:
	var side := dir.orthogonal() * half_width
	var to := from + dir * length
	var quad := PackedVector2Array([from + side, to + side, to - side, from - side])
	var color := DANGER_LOCKED if locked else DANGER
	canvas.draw_colored_polygon(quad, Color(color, 0.12 + 0.18 * progress))
	var filled := from + dir * length * progress
	canvas.draw_colored_polygon(PackedVector2Array([from + side, filled + side, filled - side, from - side]), Color(color, 0.18))
	quad.append(quad[0])
	canvas.draw_polyline(quad, Color(color, 0.85 if locked else 0.55), 3.0 if locked else 2.0)
