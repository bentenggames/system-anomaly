class_name XpOrb
extends Node2D
## Experience pickup. Drifts to a stop, then homes in once the player is within pickup radius.
## Once attracted it stays attracted. `collected` fires exactly once.

signal collected(orb: XpOrb, value: int)

const COLLECT_DISTANCE := 14.0
const MAX_SPEED := 620.0
const ATTRACT_ACCEL := 2400.0
const FRICTION := 400.0
const COLOR := Color("ffd54a")
const OUTLINE := Color("7a5a00")

var value: int = 1
var target: Player
var _velocity: Vector2 = Vector2.ZERO
var _attracted: bool = false
var _collected: bool = false
var _time: float = 0.0


func setup(p_value: int, p_target: Player, scatter_velocity: Vector2 = Vector2.ZERO) -> void:
	value = p_value
	target = p_target
	_velocity = scatter_velocity


func _physics_process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _collected:
		return
	var can_home := is_instance_valid(target) and not target.is_dead()
	if can_home and not _attracted and global_position.distance_to(target.global_position) <= target.get_pickup_radius():
		_attracted = true
	if can_home and _attracted:
		var to_target := target.global_position - global_position
		if to_target != Vector2.ZERO:
			_velocity = _velocity.move_toward(to_target.normalized() * MAX_SPEED, ATTRACT_ACCEL * delta)
	else:
		_velocity = _velocity.move_toward(Vector2.ZERO, FRICTION * delta)
	position += _velocity * delta
	if can_home and global_position.distance_to(target.global_position) <= COLLECT_DISTANCE:
		collect()


func collect() -> void:
	if _collected:
		return
	_collected = true
	collected.emit(self, value)
	queue_free()


func is_collected() -> bool:
	return _collected


func _draw() -> void:
	var y := sin(_time * 6.0) * 1.5
	var s := 6.0
	var diamond := PackedVector2Array([Vector2(0, -s + y), Vector2(s, y), Vector2(0, s + y), Vector2(-s, y)])
	draw_colored_polygon(diamond, COLOR)
	diamond.append(diamond[0])
	draw_polyline(diamond, OUTLINE, 1.5)
	draw_circle(Vector2(-1.5, -1.5 + y), 1.2, Color.WHITE)
