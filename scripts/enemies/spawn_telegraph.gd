class_name SpawnTelegraph
extends Node2D
## Warning ring shown while an enemy is spawning. Drawn above effects (z_index in scene)
## so spawns are always readable.

const COLOR := Color("ff5a5a")

var radius: float = 18.0
var progress: float = 0.0:
	set(value):
		progress = value
		queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius * progress, Color(COLOR, 0.22))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(COLOR, 0.9), 2.0)
	var arm := radius * 0.45
	draw_line(Vector2(-arm, -arm), Vector2(arm, arm), Color(COLOR, 0.7), 2.0)
	draw_line(Vector2(-arm, arm), Vector2(arm, -arm), Color(COLOR, 0.7), 2.0)
