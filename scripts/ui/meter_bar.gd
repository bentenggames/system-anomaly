class_name MeterBar
extends Control
## Simple flat bar with optional centred text (health, encounter progress).

var fill_color: Color = Color("e0474c")
var back_color: Color = Color(0, 0, 0, 0.55)
var border_color: Color = Color("0b0d12")
var font_size: int = 14
## Optional tick mark at this ratio (e.g. a boss phase threshold); negative hides it.
var marker: float = -1.0
var ratio: float = 1.0:
	set(value):
		value = clampf(value, 0.0, 1.0)
		if not is_equal_approx(value, ratio):
			ratio = value
			queue_redraw()
var text: String = "":
	set(value):
		if value != text:
			text = value
			queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, back_color)
	var inner := rect.grow(-2.0)
	if ratio > 0.0:
		var filled := Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y))
		draw_rect(filled, fill_color)
		draw_rect(Rect2(filled.position, Vector2(filled.size.x, minf(3.0, filled.size.y))), Color(1, 1, 1, 0.22))
	if marker >= 0.0:
		var x := inner.position.x + inner.size.x * marker
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), Color(1, 1, 1, 0.8), 2.0)
	draw_rect(rect, border_color, false, 2.0)
	if text != "":
		var font := get_theme_default_font()
		var baseline := (size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
		draw_string_outline(font, Vector2(0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 4, Color.BLACK)
		draw_string(font, Vector2(0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color.WHITE)
