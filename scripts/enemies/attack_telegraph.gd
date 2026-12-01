class_name AttackTelegraph
extends Node2D
## Draws its enemy's attack telegraph (lanes, aim lines, zones) in world coordinates,
## above effects (z_index in the enemy scene). Redraws only while something is shown.

var controller: EnemyController
var active: bool = false:
	set(value):
		if value or active:
			queue_redraw()
		active = value


func _ready() -> void:
	top_level = true  # draw in world coordinates
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _draw() -> void:
	if active and controller != null:
		controller.draw_telegraph(self)
