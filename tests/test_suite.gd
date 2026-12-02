class_name TestSuite
extends RefCounted
## Base class for headless test suites. Every method named test_* runs on a fresh
## suite instance; nodes added with add_node() are freed afterwards.

const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"dash", &"ability_active", &"pause", &"restart"]

var tree: SceneTree
var failures: PackedStringArray = []
var checks: int = 0
var _nodes: Array[Node] = []
var _files: PackedStringArray = []


func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
	return condition


func check_eq(actual: Variant, expected: Variant, message: String) -> bool:
	return check(actual == expected, "%s (expected %s, got %s)" % [message, expected, actual])


func check_near(actual: float, expected: float, tolerance: float, message: String) -> bool:
	return check(absf(actual - expected) <= tolerance, "%s (expected %.3f +/- %.3f, got %.3f)" % [message, expected, tolerance, actual])


## Adds `node` under the scene root; it is freed after the test.
func add_node(node: Node) -> Node:
	tree.root.add_child(node)
	_nodes.append(node)
	return node


## Deletes `path` (and its .bak/.tmp/.corrupt siblings) after the test.
func track_file(path: String) -> void:
	_files.append(path)


func physics_frames(count: int) -> void:
	for i in count:
		await tree.physics_frame


## Advances the simulation by `seconds` of physics time at the current tick rate.
func simulate(seconds: float) -> void:
	await physics_frames(roundi(seconds * Engine.physics_ticks_per_second))


func release_all_actions() -> void:
	for action in ACTIONS:
		Input.action_release(action)


func before_each() -> void:
	pass


## Called by the runner after every test.
func cleanup() -> void:
	release_all_actions()
	for node in _nodes:
		if is_instance_valid(node):
			node.queue_free()
	_nodes.clear()
	for path in _files:
		for suffix in ["", ".bak", ".tmp", ".corrupt", ".bak.corrupt"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_files.clear()
	tree.paused = false
	Engine.physics_ticks_per_second = 60
	await tree.process_frame
	await tree.process_frame
