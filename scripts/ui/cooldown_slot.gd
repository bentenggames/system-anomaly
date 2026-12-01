class_name CooldownSlot
extends Control
## Ability button display: highlighted when ready, shaded with a countdown otherwise.

const SLOT_SIZE := Vector2(116, 76)
const IDLE_BORDER := Color(0.35, 0.37, 0.42)

var title: String = ""
var key_hint: String = ""
var accent: Color = Color.WHITE
var _remaining: float = 0.0
var _ratio: float = 0.0


func _ready() -> void:
	custom_minimum_size = SLOT_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## remaining in seconds; ratio 1 = just used, 0 = ready.
func set_state(remaining: float, ratio: float) -> void:
	if is_equal_approx(remaining, _remaining) and is_equal_approx(ratio, _ratio):
		return
	_remaining = remaining
	_ratio = ratio
	queue_redraw()


func is_ready() -> bool:
	return _ratio <= 0.0


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var ready := is_ready()
	draw_rect(rect, Color(0.05, 0.06, 0.09, 0.88))
	if ready:
		draw_rect(rect.grow(-4.0), Color(accent, 0.22))
	else:
		# Shade the unrecharged fraction from the top down.
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y * _ratio)), Color(0, 0, 0, 0.55))
	draw_rect(rect, accent if ready else IDLE_BORDER, false, 3.0 if ready else 2.0)

	var font := get_theme_default_font()
	var w := size.x
	_draw_text(font, Vector2(0, 17), title, 13, Color(1, 1, 1, 0.85), w)
	if ready:
		_draw_text(font, Vector2(0, 46), "READY", 16, accent, w)
	else:
		_draw_text(font, Vector2(0, 48), "%.1f" % _remaining, 22, Color.WHITE, w)
	_draw_text(font, Vector2(0, size.y - 8.0), key_hint, 12, Color(1, 1, 1, 0.6), w)


func _draw_text(font: Font, pos: Vector2, value: String, font_size: int, color: Color, width: float) -> void:
	draw_string_outline(font, pos, value, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color.BLACK)
	draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
