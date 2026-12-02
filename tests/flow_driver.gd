class_name FlowDriver
extends RefCounted
## Helpers for tests that drive the real game flow (town -> map -> rooms -> settlement).

const MAIN_SCENE := "res://scenes/main.tscn"


## Main scene with a throwaway save file (never the player's real save).
static func make_main(suite: TestSuite, save_path: String = "") -> GameFlow:
	var main := (load(MAIN_SCENE) as PackedScene).instantiate() as GameFlow
	main.save_path = save_path if save_path != "" else "user://test_save_%d.json" % randi()
	suite.track_file(main.save_path)
	suite.add_node(main)
	return main


## Simulates closing and reopening the game: frees `main` and starts a new one on the
## same save file (the save on disk is all that survives).
static func relaunch(suite: TestSuite, main: GameFlow) -> GameFlow:
	var path := main.save_path
	var legacy := main.legacy_save_path
	main.queue_free()
	await suite.physics_frames(2)
	var fresh := (load(MAIN_SCENE) as PackedScene).instantiate() as GameFlow
	fresh.save_path = path
	fresh.legacy_save_path = legacy
	suite.add_node(fresh)
	await suite.physics_frames(1)
	return fresh


## Walks the map (winning fights, taking the first reward, resolving rooms with
## advance()) until the player stands in room `target`. Returns false if it got stuck.
static func walk_to(main: GameFlow, suite: TestSuite, target: int) -> bool:
	for step in 100:
		if main.run == null or main.run.outcome != RunState.Outcome.IN_PROGRESS:
			return false
		if main.run.current_node == target and main.screen != GameFlow.Screen.MAP:
			return true
		var next := -1
		if main.screen == GameFlow.Screen.MAP:
			var path := path_to(main.run, target)
			if path.is_empty():
				return false
			next = path[0]
		await advance(main, suite, next)
		await suite.physics_frames(1)
	return false


## First expedition seed (from `start`) whose map has a room of `type`, and that room.
static func seed_with(dungeon: ExpeditionData, type: MapNode.Type, start: int = 1) -> Vector2i:
	for s in range(start, start + 200):
		var map := MapGenerator.generate(dungeon, s)
		for n in map.nodes:
			if n.type == type:
				return Vector2i(s, n.id)
	return Vector2i(-1, -1)


## The save file's active run as written on disk (null if none or unreadable).
static func saved_run(path: String) -> Variant:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data.get("active_run")


static func press_key(tree: SceneTree, key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key  # real events carry both; built-in ui_* actions match keycode
		event.pressed = pressed
		tree.root.push_input(event)


## Shortest list of node ids from the current position to `target` (empty if unreachable).
static func path_to(run: RunState, target: int) -> Array[int]:
	var parents := {}
	var queue: Array[int] = []
	for id in run.available_nodes():
		parents[id] = -1
		queue.append(id)
	while not queue.is_empty():
		var id: int = queue.pop_front()
		if id == target:
			var path: Array[int] = []
			while id != -1:
				path.push_front(id)
				id = parents[id]
			return path
		for nxt in run.map.node(id).next:
			if not parents.has(nxt):
				parents[nxt] = id
				queue.append(nxt)
	return []


## Resolves the current screen with a simple policy and waits for it to change.
## Fights are won instantly (invulnerable player; timer or boss forced to finish).
static func advance(main: GameFlow, suite: TestSuite, next_node: int = -1, extract: bool = false) -> void:
	match main.screen:
		GameFlow.Screen.MAP:
			var target := next_node if next_node >= 0 else main.run.available_nodes()[0]
			main.select_node(target)
		GameFlow.Screen.PLAYING:
			var encounter := main.encounter
			encounter.player.debug_invulnerable = true
			if encounter.is_boss_room():
				encounter.boss.activate_now()
				encounter.boss.take_hit(1000000.0)
			else:
				encounter.elapsed = encounter.data.duration
			await suite.physics_frames(2)
		GameFlow.Screen.REWARD:
			main.choose_upgrade(0)
		GameFlow.Screen.NODE:
			var labels := main.node_option_labels()
			var pick := 0
			if main.node_mode == &"extraction":
				pick = 0 if extract else 1
			elif main.node_mode == &"merchant":
				pick = labels.size() - 1  # Leave
			else:
				while pick < labels.size() - 1 and not main.choice_panel.is_option_enabled(pick):
					pick += 1
			main.choose_option(pick)
