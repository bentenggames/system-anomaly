class_name LineEffect
extends Node2D
## Fading line from this node's position to `end_point` (local). Frees itself.

## Live instances, used by Fx to cap effect counts.
static var alive: int = 0

var color: Color = Color.WHITE
var width: float = 3.0
var duration: float = 0.15
var end_point: Vector2 = Vector2.ZERO
var _t: float = 0.0


func _enter_tree() -> void:
	alive += 1


func _exit_tree() -> void:
	alive -= 1


func _ready() -> void:
	z_index = 12
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var a := 1.0 - _t / maxf(duration, 0.001)
	draw_line(Vector2.ZERO, end_point, Color(color, a), width)
	draw_line(Vector2.ZERO, end_point, Color(1, 1, 1, a), width * 0.35)
