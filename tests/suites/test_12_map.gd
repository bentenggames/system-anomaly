extends TestSuite
## Seeded dungeon map generation: connectivity, rules and determinism.

const EXPEDITION := "res://data/expeditions/goblin_caverns.tres"

var expedition: ExpeditionData


func before_each() -> void:
	expedition = load(EXPEDITION) as ExpeditionData


func test_every_generated_map_is_valid() -> void:
	var cfg := expedition.map_config
	var problems := 0
	for s in 300:
		var map := MapGenerator.generate(expedition, 1000 + s)
		var errors := _validate(map, cfg)
		if not errors.is_empty():
			problems += 1
			if problems <= 3:
				check(false, "seed %d: %s" % [1000 + s, ", ".join(errors)])
	check_eq(problems, 0, "invalid maps out of 300")


func _validate(map: DungeonMap, cfg: MapConfig) -> PackedStringArray:
	var errors := PackedStringArray()
	if map.row_count() != cfg.rows + 1:
		errors.append("row count")
	if map.rows[map.row_count() - 1].size() != 1 or map.node(map.boss_id()).type != MapNode.Type.BOSS:
		errors.append("single boss on the last row")
	var reach_boss := {map.boss_id(): true}
	for r in range(map.row_count() - 2, -1, -1):
		var ids := map.rows[r]
		for id in ids:
			var n := map.node(id)
			if n.next.is_empty():
				errors.append("dead end at %d" % id)
			for nxt in n.next:
				if map.node(nxt).row != r + 1:
					errors.append("edge skips or goes back at %d" % id)
				if reach_boss.has(nxt):
					reach_boss[id] = true
			if not reach_boss.has(id):
				errors.append("node %d cannot reach the boss" % id)
		# Non-crossing edges between rows r and r+1.
		for a in ids:
			for b in ids:
				if map.node(a).column < map.node(b).column:
					for ta in map.node(a).next:
						for tb in map.node(b).next:
							if map.node(ta).column > map.node(tb).column:
								errors.append("crossing edges")
	for r in range(1, map.row_count()):
		for id in map.rows[r]:
			if map.previous(id).is_empty():
				errors.append("unreachable node %d" % id)
	for id in map.rows[0]:
		if map.node(id).type != MapNode.Type.COMBAT:
			errors.append("entrance rooms must be fights")
	var pre_boss := map.rows[map.row_count() - 2]
	var exits := 0
	for id in pre_boss:
		var t := map.node(id).type
		if t == MapNode.Type.EXTRACTION:
			exits += 1
		elif t != MapNode.Type.REST:
			errors.append("pre-boss row must be rest stops and an exit")
	if exits != 1:
		errors.append("pre-boss row needs exactly one exit")
	for r in cfg.extraction_rows:
		var count := 0
		for id in map.rows[r]:
			if map.node(id).type == MapNode.Type.EXTRACTION:
				count += 1
		if count != 1:
			errors.append("row %d needs one exit" % r)
	if map.type_counts().get(MapNode.Type.MERCHANT, 0) > cfg.max_merchants:
		errors.append("too many merchants")
	for n in map.nodes:
		if n.type == MapNode.Type.ELITE and n.row < cfg.elite_min_row:
			errors.append("elite too early")
		if n.is_fight() and n.encounter == null:
			errors.append("fight without encounter")
	if map.min_fights_any_route() < cfg.min_fights_per_route:
		errors.append("a route has too few fights")
	return errors


func test_same_seed_same_map() -> void:
	for s in [1, 42, 98765]:
		var a := MapGenerator.generate(expedition, s)
		var b := MapGenerator.generate(expedition, s)
		check_eq(_signature(a), _signature(b), "seed %d regenerates identically" % s)
		check_eq(a.generator_version, MapGenerator.GENERATOR_VERSION, "version recorded")
	var distinct := {}
	for s in 20:
		distinct[_signature(MapGenerator.generate(expedition, s))] = true
	check(distinct.size() >= 15, "different seeds give different maps (%d/20)" % distinct.size())


func _signature(map: DungeonMap) -> String:
	var parts: PackedStringArray = []
	for n in map.nodes:
		parts.append("%d:%d:%s:%s:%s" % [n.id, n.type, n.next, n.encounter.resource_path if n.encounter != null else "", n.node_seed])
	return "|".join(parts)


func test_maps_offer_meaningful_variety() -> void:
	var totals := {}
	var routes_with_choice := 0
	for s in 100:
		var map := MapGenerator.generate(expedition, 5000 + s)
		for t: int in map.type_counts():
			totals[t] = totals.get(t, 0) + map.type_counts()[t]
		var branching := 0
		for n in map.nodes:
			if n.next.size() >= 2:
				branching += 1
		if branching >= 3:
			routes_with_choice += 1
	for t in [MapNode.Type.ELITE, MapNode.Type.TREASURE, MapNode.Type.EVENT, MapNode.Type.MERCHANT, MapNode.Type.REST, MapNode.Type.EXTRACTION]:
		check(totals.get(t, 0) > 0, "%s rooms appear" % MapNode.TYPE_NAMES[t])
	check(routes_with_choice >= 90, "almost every map has several forks (%d/100)" % routes_with_choice)


func test_selection_legality() -> void:
	var run := RunState.new(expedition, 2024)
	var boss := run.map.boss_id()
	check(not run.can_select(boss), "cannot start at the boss")
	check(not run.select(boss), "select refuses illegal nodes")
	check_eq(run.current_node, -1, "state unchanged after an illegal choice")
	var start := run.available_nodes()[0]
	check(run.select(start), "entrance room is legal")
	for other in run.map.start_nodes():
		if other != start:
			check(not run.can_select(other), "cannot switch to a sibling entrance room")
	check_eq(run.available_nodes(), run.map.node(start).next, "then only connected rooms")
