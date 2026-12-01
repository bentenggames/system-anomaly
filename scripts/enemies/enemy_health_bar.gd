class_name EnemyHealthBar
extends Node2D
## Small HP bar above a damaged enemy. Redraws only when the ratio changes, and sits
## on its own z layer (scene) so all bars render together after the enemy sprites.

const BACK := Color(0, 0, 0, 0.7)
const FILL := Color("ff6b5a")

var width: float = 26.0
var ratio: float = 1.0:
	set(value):
		if not is_equal_approx(value, ratio):
			ratio = value
			queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-width * 0.5, 0.0, width, 3.0), BACK)
	draw_rect(Rect2(-width * 0.5, 0.0, width * ratio, 3.0), FILL)
