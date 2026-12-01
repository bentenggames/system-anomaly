class_name FloatingText
extends Node2D
## Damage number that rises and fades, then frees itself.

const WIDTH := 80.0

var text: String = ""
var color: Color = Color.WHITE
var font_size: int = 14
var duration: float = 0.6
var rise: float = 26.0
## World position the text rises from.
var origin: Vector2 = Vector2.ZERO
var _t: float = 0.0
## Live instances, used by Fx to cap effect counts.
static var alive: int = 0


func _enter_tree() -> void:
	alive += 1


func _exit_tree() -> void:
	alive -= 1


func _ready() -> void:
	z_index = 60
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		queue_free()
		return
	var k := _t / duration
	global_position = origin + Vector2(0, -rise * (1.0 - pow(1.0 - k, 2.0)))
	queue_redraw()


func _draw() -> void:
	var k := _t / duration
	var alpha := 1.0 - maxf(k - 0.5, 0.0) * 2.0
	var font := ThemeDB.fallback_font
	var pos := Vector2(-WIDTH * 0.5, 0)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, font_size, 4, Color(0, 0, 0, alpha))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, font_size, Color(color, alpha))
