class_name Sfx
extends RefCounted
## Gameplay-side shortcut to the Audio autoload. Safe when it is missing (tools).


static func play(key: StringName, pitch: float = 1.0) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var audio := tree.root.get_node_or_null(^"Audio")
	if audio != null:
		audio.play(key, pitch)
