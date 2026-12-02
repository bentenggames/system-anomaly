class_name MapGenerator
extends RefCounted
## Seeded dungeon map generation (Slay the Spire style: rows of choices, the map
## moves upward, every route ends at the boss).
##
## Connectivity is guaranteed by construction: neighbouring rows are joined by a
## monotone lattice path from (first, first) to (last, last), which gives every node
## at least one incoming and one outgoing edge and never crosses edges. Extra
## branches are only added where they cannot cross. Content rules are then checked
## (e.g. every route has enough fights); if a layout fails, the next attempt uses a
## seed derived from (seed, attempt), so results stay deterministic.
##
## Same seed + GENERATOR_VERSION -> same map. Bump the version when the algorithm
## changes (saved runs can then detect that regeneration would differ).

const GENERATOR_VERSION := 1
const MAX_ATTEMPTS := 64


static func generate(expedition: ExpeditionData, seed: int) -> DungeonMap:
	var cfg := expedition.map_config
	var map: DungeonMap
	for attempt in MAX_ATTEMPTS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed, attempt, GENERATOR_VERSION])
		map = _build(expedition, cfg, rng)
		map.seed = seed
		if map.min_fights_any_route() >= cfg.min_fights_per_route:
			break
	return map


static func _build(expedition: ExpeditionData, cfg: MapConfig, rng: RandomNumberGenerator) -> DungeonMap:
	var map := DungeonMap.new()
	map.generator_version = GENERATOR_VERSION
	var row_total := cfg.rows + 1  # + boss row
	for r in row_total:
		var width: int
		if r == row_total - 1:
			width = 1
		elif r == 0 or r == row_total - 2:
			width = rng.randi_range(2, mini(3, cfg.max_width))
		else:
			width = rng.randi_range(cfg.min_width, cfg.max_width)
		var ids := PackedInt32Array()
		for c in width:
			var n := MapNode.new()
			n.id = map.nodes.size()
			n.row = r
			n.column = c
			var jitter := rng.randf_range(-0.04, 0.04) if width > 1 else 0.0
			n.x = (c + 1.0) / (width + 1.0) + jitter
			map.nodes.append(n)
			ids.append(n.id)
		map.rows.append(ids)
	for r in row_total - 1:
		_connect_rows(map, map.rows[r], map.rows[r + 1], cfg.branch_chance, rng)
	_assign_types(map, expedition, cfg, rng)
	for n in map.nodes:
		n.node_seed = hash([map.seed, n.id, rng.randi()])
	return map


## Monotone lattice path between rows a and b, plus optional non-crossing branches.
static func _connect_rows(map: DungeonMap, a: PackedInt32Array, b: PackedInt32Array, branch_chance: float, rng: RandomNumberGenerator) -> void:
	var i := 0
	var j := 0
	_link(map, a[0], b[0])
	while i < a.size() - 1 or j < b.size() - 1:
		var can_i := i < a.size() - 1
		var can_j := j < b.size() - 1
		var step := rng.randi_range(0, 2)
		if not can_i:
			step = 1
		elif not can_j:
			step = 0
		match step:
			0:
				i += 1
			1:
				j += 1
			_:
				# Diagonal: optionally add one of the two in-between edges (never both,
				# they would cross each other).
				if rng.randf() < branch_chance:
					if rng.randf() < 0.5:
						_link(map, a[i], b[j + 1])
					else:
						_link(map, a[i + 1], b[j])
				i += 1
				j += 1
		_link(map, a[i], b[j])


static func _link(map: DungeonMap, from_id: int, to_id: int) -> void:
	var from := map.nodes[from_id]
	if not to_id in from.next:
		from.next.append(to_id)
		from.next.sort()


static func _assign_types(map: DungeonMap, expedition: ExpeditionData, cfg: MapConfig, rng: RandomNumberGenerator) -> void:
	var last_regular := map.rows.size() - 2
	var merchants := 0
	for r in map.rows.size():
		var ids := map.rows[r]
		if r == map.rows.size() - 1:
			map.nodes[ids[0]].type = MapNode.Type.BOSS
			map.nodes[ids[0]].encounter = expedition.boss_encounter
			continue
		if r == 0:
			for id in ids:
				map.nodes[id].type = MapNode.Type.COMBAT
		elif r == last_regular:
			for id in ids:
				map.nodes[id].type = MapNode.Type.REST
			map.nodes[ids[rng.randi_range(0, ids.size() - 1)]].type = MapNode.Type.EXTRACTION
		else:
			var merchant_in_row := false
			for id in ids:
				var type := _weighted_type(cfg, r, merchants < cfg.max_merchants and not merchant_in_row, rng)
				if type == MapNode.Type.MERCHANT:
					merchants += 1
					merchant_in_row = true
				map.nodes[id].type = type
			if r in cfg.extraction_rows:
				map.nodes[ids[rng.randi_range(0, ids.size() - 1)]].type = MapNode.Type.EXTRACTION
		for id in ids:
			var n := map.nodes[id]
			if n.type == MapNode.Type.COMBAT:
				n.encounter = _pick_combat(expedition, r, last_regular, rng)
			elif n.type == MapNode.Type.ELITE:
				n.encounter = expedition.elite_pool[rng.randi_range(0, expedition.elite_pool.size() - 1)]


static func _weighted_type(cfg: MapConfig, row: int, merchant_allowed: bool, rng: RandomNumberGenerator) -> MapNode.Type:
	var options: Array[MapNode.Type] = [MapNode.Type.COMBAT, MapNode.Type.EVENT]
	var weights: Array[float] = [cfg.combat_weight, cfg.event_weight]
	if row >= cfg.elite_min_row:
		options.append(MapNode.Type.ELITE)
		weights.append(cfg.elite_weight)
	if row >= cfg.treasure_min_row:
		options.append(MapNode.Type.TREASURE)
		weights.append(cfg.treasure_weight)
	if row >= cfg.merchant_min_row and merchant_allowed:
		options.append(MapNode.Type.MERCHANT)
		weights.append(cfg.merchant_weight)
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	for i in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			return options[i]
	return options[options.size() - 1]


## Deeper rows draw harder fights: row r picks from pool indices [tier - 1, tier].
static func _pick_combat(expedition: ExpeditionData, row: int, last_regular: int, rng: RandomNumberGenerator) -> EncounterData:
	var pool := expedition.combat_pool
	var tier := clampi(roundi(float(row) / maxf(last_regular - 1, 1) * (pool.size() - 1)), 0, pool.size() - 1)
	var low := maxi(tier - 1, 0)
	return pool[rng.randi_range(low, tier)]
