class_name NodeUtils
extends RefCounted
## Small scene-tree helpers shared by gameplay code.


## Adds `child` under `parent` already placed at `global_pos`.
##
## Always use this to spawn physics objects. Setting the position *after* add_child
## creates the body at the parent's origin first; kinematic bodies only apply the
## teleport on the next physics step, so for one step a "phantom" body exists at the
## origin and can trigger overlaps there (found by test_projectile_stops_at_first_enemy).
static func add_at(parent: Node, child: Node2D, global_pos: Vector2) -> void:
	var parent_2d := parent as Node2D
	if parent_2d != null and parent_2d.is_inside_tree():
		child.position = parent_2d.to_local(global_pos)
	else:
		child.position = global_pos
	parent.add_child(child)
	# Start interpolation from the spawn point instead of blending in from elsewhere.
	child.reset_physics_interpolation()
