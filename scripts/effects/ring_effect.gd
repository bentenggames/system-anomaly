class_name RingEffect
extends Node2D
## Short-lived expanding ring / filled circle. Frees itself when finished.

var color: Color = Color.WHITE
var start_radius: float = 0.0
var end_radius: float = 32.0
var duration: float = 0.3
## Outline width; 0 disables the outline.
var width: float = 3.0
var filled: bool = false
var fill_alpha: float = 0.35
var _t: float = 0.0
## Live instances, used by Fx to cap effect counts.
static var alive: int = 0


func _enter_tree() -> void:
	alive += 1


func _exit_tree() -> void:
	alive -= 1


func _ready() -> void:
	z_index = 10
	# Animated from _process; never interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / maxf(duration, 0.001), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - k, 3.0)  # ease-out cubic
	var r := lerpf(start_radius, end_radius, eased)
	var a := color.a * (1.0 - k)
	if filled:
		draw_circle(Vector2.ZERO, r, Color(color, a * fill_alpha))
	if width > 0.0:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(color, a), width)
