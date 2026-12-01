class_name TargetingReticle
extends Node2D
## World-space aim indicator for the active ability. Bright when ready,
## grey with a refill arc while on cooldown.

const COOLDOWN_COLOR := Color(0.62, 0.64, 0.7)

var radius: float = 90.0
var color: Color = Color.ORANGE
var cooldown_ratio: float = 0.0:
	set(value):
		if not is_equal_approx(value, cooldown_ratio):
			cooldown_ratio = value
			queue_redraw()


func _ready() -> void:
	top_level = true  # position is set in world coordinates
	z_index = 70  # above effects and telegraphs
	# Moved every rendered frame from _process, so it must not be physics-interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _draw() -> void:
	var ready := cooldown_ratio <= 0.0
	if ready:
		draw_circle(Vector2.ZERO, radius, Color(color, 0.08))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, 0.85), 2.0)
	else:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(COOLDOWN_COLOR, 0.35), 1.5)
		var filled := TAU * (1.0 - cooldown_ratio)
		draw_arc(Vector2.ZERO, radius + 4.0, -PI / 2.0, -PI / 2.0 + filled, 48, Color(COOLDOWN_COLOR, 0.8), 3.0)
	var c := Color(color, 0.9) if ready else Color(COOLDOWN_COLOR, 0.6)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(dir * 4.0, dir * 10.0, c, 2.0)
