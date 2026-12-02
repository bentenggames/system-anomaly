class_name RunSerializer
extends RefCounted
## Saves an expedition in progress (RunState) as plain JSON-safe values, and restores it.
##
## What is saved is the last safe checkpoint (RunState.phase): the map, the start of a
## fight (the fight restarts from its seed; nothing collected in the unfinished attempt
## is kept), a waiting reward offer (the exact offer, never rerolled), or an unresolved
## room (merchant purchases and rolled stock included).
##
## The generated map is stored whole rather than regenerated, so a later MapGenerator
## version can still resume an older expedition. Restoring checks every id, index and
## number; anything inconsistent is refused with a readable reason instead of guessed.

const FORMAT := 1
const MAX_NODES := 200
const MAX_HEALTH_VALUE := 100000.0


static func to_dict(run: RunState) -> Dictionary:
	var nodes: Array = []
	for n in run.map.nodes:
		nodes.append({"id": n.id, "row": n.row, "column": n.column, "x": n.x, "type": int(n.type),
			"encounter": encounter_key(n.encounter), "next": Array(n.next), "seed": n.node_seed})
	var rows: Array = []
	for row in run.map.rows:
		rows.append(Array(row))
	var stacks := {}
	for id: StringName in run.stacks:
		stacks[String(id)] = run.stacks[id]
	var sold := {}
	for node_id: int in run.sold:
		sold[str(node_id)] = run.sold[node_id].duplicate()
	var stocks := {}
	for node_id: int in run.merchant_stocks:
		stocks[str(node_id)] = _id_strings(run.merchant_stocks[node_id])
	var offer: Array = []
	for upgrade in run.pending_offer:
		offer.append(String(upgrade.id))
	return {
		"format": FORMAT, "run_id": run.run_id, "expedition": String(run.expedition.id), "seed": run.seed,
		"generator_version": run.map.generator_version,
		"loadout": {"level": run.loadout.level, "talent": String(run.loadout.talent.id) if run.loadout.talent != null else "",
			"items": _id_strings(run.loadout.item_ids())},
		"phase": int(run.phase), "current_node": run.current_node, "visited": Array(run.visited),
		"health": run.health, "pending_heal": run.pending_heal,
		"stacks": stacks, "picks": _id_strings(run.picks), "pending_offer": offer,
		"gold": run.gold, "xp": run.xp, "kills": run.kills, "time": run.time, "fights_won": run.fights_won,
		"last_fight_gold": run.last_fight_gold, "sold": sold, "merchant_stocks": stocks,
		"log": run.log.duplicate(true),
		"map": {"rows": rows, "nodes": nodes},
	}


## The encounter's file name without extension (e.g. "room_1_goblin_warren"), "" for none.
static func encounter_key(encounter: EncounterData) -> String:
	return encounter.resource_path.get_file().get_basename() if encounter != null else ""


## Restores a saved expedition. Returns null and fills `errors` when anything is invalid.
static func from_dict(data: Variant, dungeons: Array[ExpeditionData], config: CharacterConfig, errors: PackedStringArray) -> RunState:
	var r := _Reader.new(errors)
	var d := r.dict(data, "active run")
	if not r.ok():
		return null
	if r.whole(d, "format", FORMAT, FORMAT) != FORMAT:
		return null
	var expedition_id := r.text(d, "expedition")
	var expedition: ExpeditionData = null
	for dungeon in dungeons:
		if String(dungeon.id) == expedition_id:
			expedition = dungeon
	if expedition == null:
		r.fail("unknown dungeon '%s'" % expedition_id)
		return null
	var map := _read_map(r, r.dict(d.get("map"), "map"), expedition)
	var loadout_in := r.dict(d.get("loadout"), "loadout")
	var level := r.whole(loadout_in, "level", 1, 1000)
	var talent := StringName(r.text(loadout_in, "talent", true))
	var items := r.ids(loadout_in, "items")
	var run_id := r.text(d, "run_id")
	var run_seed := r.whole(d, "seed", -(1 << 62), 1 << 62)
	if not r.ok():
		return null
	var run := RunState.new(expedition, run_seed, null, Loadout.build(config, level, talent, items), map)
	run.run_id = run_id
	run.map.generator_version = r.whole(d, "generator_version", 0, 1 << 30)
	run.phase = r.whole(d, "phase", 0, RunState.Phase.size() - 1) as RunState.Phase
	run.current_node = r.whole(d, "current_node", -1, map.nodes.size() - 1)
	for id: Variant in r.array(d, "visited"):
		if r.is_whole_in(id, 0, map.nodes.size() - 1, "visited"):
			run.visited.append(int(id))
	run.health = r.number(d, "health", -1.0, MAX_HEALTH_VALUE)
	run.pending_heal = r.number(d, "pending_heal", 0.0, MAX_HEALTH_VALUE)
	run.gold = r.whole(d, "gold", 0, 1 << 40)
	run.xp = r.whole(d, "xp", 0, 1 << 40)
	run.kills = r.whole(d, "kills", 0, 1 << 40)
	run.fights_won = r.whole(d, "fights_won", 0, 10000)
	run.time = r.number(d, "time", 0.0, 1.0e9)
	run.last_fight_gold = r.whole(d, "last_fight_gold", 0, 1 << 40)
	var stacks_in := r.dict(d.get("stacks"), "stacks")
	for key: Variant in stacks_in:
		var upgrade := run.upgrade_by_id(StringName(str(key)))
		if upgrade == null:
			r.fail("unknown upgrade '%s'" % key)
			continue
		if r.is_whole_in(stacks_in[key], 1, upgrade.max_stacks, "stacks.%s" % key):
			run.stacks[upgrade.id] = int(stacks_in[key])
	for id in r.ids(d, "picks"):
		if run.upgrade_by_id(id) == null:
			r.fail("unknown upgrade '%s' in picks" % id)
		run.picks.append(id)
	for id in r.ids(d, "pending_offer"):
		var upgrade := run.upgrade_by_id(id)
		if upgrade == null:
			r.fail("unknown upgrade '%s' in the reward offer" % id)
		else:
			run.pending_offer.append(upgrade)
	if run.pending_offer.size() > expedition.offer_count:
		r.fail("reward offer has %d choices" % run.pending_offer.size())
	var sold_in := r.dict(d.get("sold"), "sold")
	for key: Variant in sold_in:
		var node_id := r.node_key(key, map)
		var indices: Array = []
		for index: Variant in r.array(sold_in, key):
			if r.is_whole_in(index, -1, expedition.merchant_offers - 1, "sold"):
				indices.append(int(index))
		run.sold[node_id] = indices
	var stocks_in := r.dict(d.get("merchant_stocks"), "merchant_stocks")
	for key: Variant in stocks_in:
		var node_id := r.node_key(key, map)
		var stock: Array[StringName] = []
		for id in r.ids(stocks_in, key):
			if run.upgrade_by_id(id) == null:
				r.fail("unknown upgrade '%s' in merchant stock" % id)
			stock.append(id)
		run.merchant_stocks[node_id] = stock
	for entry: Variant in r.array(d, "log"):
		if entry is Dictionary:
			var clean: Dictionary = entry.duplicate()
			clean["type"] = int(clean.get("type", 0))
			run.log.append(clean)
	if r.ok():
		_check_progress(r, run)
	return run if r.ok() else null


## Position, route and phase must agree with the map.
static func _check_progress(r: _Reader, run: RunState) -> void:
	var map := run.map
	var previous := -1
	for id in run.visited:
		if previous < 0 and map.node(id).row != 0:
			r.fail("the route does not start at the entrance")
			return
		if previous >= 0 and not id in map.node(previous).next:
			r.fail("the route uses a path that does not exist (%d → %d)" % [previous, id])
			return
		previous = id
	if run.current_node != previous:
		r.fail("current room %d is not the last visited room" % run.current_node)
		return
	var n := run.current()
	match run.phase:
		RunState.Phase.MAP:
			if n != null and n.type == MapNode.Type.BOSS:
				r.fail("the boss room cannot be a map checkpoint")
		RunState.Phase.FIGHT:
			if n == null or not n.is_fight():
				r.fail("fight checkpoint outside a fight room")
		RunState.Phase.REWARD:
			if n == null or not (n.type == MapNode.Type.COMBAT or n.type == MapNode.Type.ELITE):
				r.fail("reward checkpoint outside a won fight")
		RunState.Phase.ROOM:
			if n == null or n.is_fight():
				r.fail("room checkpoint outside a room")
	if run.health == 0.0 or (run.health < 0.0 and run.health != -1.0):
		r.fail("health %s is not playable" % run.health)


static func _read_map(r: _Reader, d: Dictionary, expedition: ExpeditionData) -> DungeonMap:
	var map := DungeonMap.new()
	var nodes_in := r.array(d, "nodes")
	var rows_in := r.array(d, "rows")
	if not r.ok():
		return map
	if nodes_in.size() < 2 or nodes_in.size() > MAX_NODES or rows_in.size() < 2:
		r.fail("map has %d rooms in %d rows" % [nodes_in.size(), rows_in.size()])
		return map
	var encounters := {}
	for encounter in expedition.combat_pool + expedition.elite_pool:
		encounters[encounter_key(encounter)] = encounter
	var last := nodes_in.size() - 1
	for i in nodes_in.size():
		var nd := r.dict(nodes_in[i], "map room %d" % i)
		var n := MapNode.new()
		n.id = r.whole(nd, "id", i, i)
		n.row = r.whole(nd, "row", 0, rows_in.size() - 1)
		n.column = r.whole(nd, "column", 0, MAX_NODES)
		n.x = r.number(nd, "x", -1.0, 2.0)
		n.type = r.whole(nd, "type", 0, MapNode.Type.size() - 1) as MapNode.Type
		n.node_seed = r.whole(nd, "seed", -(1 << 62), 1 << 62)
		for nxt: Variant in r.array(nd, "next"):
			if r.is_whole_in(nxt, 0, last, "map room %d next" % i):
				n.next.append(int(nxt))
		var key := r.text(nd, "encounter", true)
		if n.type == MapNode.Type.BOSS:
			if key != encounter_key(expedition.boss_encounter):
				r.fail("map room %d: unknown boss room '%s'" % [i, key])
			n.encounter = expedition.boss_encounter
		elif n.type == MapNode.Type.COMBAT or n.type == MapNode.Type.ELITE:
			if not encounters.has(key):
				r.fail("map room %d: unknown fight '%s'" % [i, key])
			n.encounter = encounters.get(key)
		map.nodes.append(n)
	var seen := {}
	for row_index in rows_in.size():
		var ids := PackedInt32Array()
		var row_in: Variant = rows_in[row_index]
		if not row_in is Array or (row_in as Array).is_empty():
			r.fail("map row %d is empty or invalid" % row_index)
			return map
		for id: Variant in row_in:
			if not r.is_whole_in(id, 0, last, "map row %d" % row_index):
				return map
			if seen.has(int(id)) or map.nodes[int(id)].row != row_index:
				r.fail("map room %d is listed in the wrong row" % int(id))
				return map
			seen[int(id)] = true
			ids.append(int(id))
		map.rows.append(ids)
	if seen.size() != map.nodes.size():
		r.fail("some map rooms are in no row")
		return map
	var boss_row := map.rows[map.rows.size() - 1]
	if boss_row.size() != 1 or map.nodes[boss_row[0]].type != MapNode.Type.BOSS:
		r.fail("the last map row must be the boss")
	for n in map.nodes:
		if n.type == MapNode.Type.BOSS and n.id != boss_row[0]:
			r.fail("more than one boss room")
		if n.row < map.rows.size() - 1 and n.next.is_empty():
			r.fail("map room %d is a dead end" % n.id)
		for nxt in n.next:
			if map.nodes[nxt].row != n.row + 1:
				r.fail("map path %d → %d does not go up one floor" % [n.id, nxt])
	return map


static func _id_strings(ids: Array) -> Array:
	var result: Array = []
	for id: Variant in ids:
		result.append(String(id))
	return result


## Reads typed values from parsed JSON and collects every problem as readable text.
class _Reader:
	var errors: PackedStringArray

	func _init(p_errors: PackedStringArray) -> void:
		errors = p_errors

	func ok() -> bool:
		return errors.is_empty()

	func fail(message: String) -> void:
		if errors.size() < 8:
			errors.append(message)

	func dict(value: Variant, what: String) -> Dictionary:
		if value is Dictionary:
			return value
		fail("%s is not an object" % what)
		return {}

	func array(d: Dictionary, key: Variant) -> Array:
		var value: Variant = d.get(key)
		if value is Array:
			return value
		fail("%s is not a list" % key)
		return []

	func text(d: Dictionary, key: String, allow_empty: bool = false) -> String:
		var value: Variant = d.get(key)
		if value is String and (allow_empty or value != ""):
			return value
		fail("%s is missing or not text" % key)
		return ""

	func is_whole_in(value: Variant, low: int, high: int, what: String) -> bool:
		if CharacterState._is_whole(value) and int(value) >= low and int(value) <= high:
			return true
		fail("%s has an invalid value (%s)" % [what, value])
		return false

	func whole(d: Dictionary, key: String, low: int, high: int) -> int:
		var value: Variant = d.get(key)
		return int(value) if is_whole_in(value, low, high, key) else low

	func number(d: Dictionary, key: String, low: float, high: float) -> float:
		var value: Variant = d.get(key)
		if (value is float or value is int) and is_finite(float(value)) and float(value) >= low and float(value) <= high:
			return float(value)
		fail("%s has an invalid value (%s)" % [key, value])
		return low

	func ids(d: Dictionary, key: Variant) -> Array[StringName]:
		var result: Array[StringName] = []
		for value: Variant in array(d, key):
			if value is String and value != "":
				result.append(StringName(value))
			else:
				fail("%s contains an invalid id" % key)
		return result

	func node_key(key: Variant, map: DungeonMap) -> int:
		var text_key := str(key)
		if text_key.is_valid_int() and int(text_key) >= 0 and int(text_key) < map.nodes.size():
			return int(text_key)
		fail("unknown map room '%s'" % text_key)
		return -1
