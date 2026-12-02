class_name DungeonMap
extends RefCounted
## A generated dungeon: rows of nodes with forward-only edges to the next row.
## Row 0 is the entrance; the last row holds the boss.

var seed: int = 0
var generator_version: int = 0
var nodes: Array[MapNode] = []
## rows[r] = node ids in row r, left to right.
var rows: Array[PackedInt32Array] = []


func node(id: int) -> MapNode:
	return nodes[id]


func start_nodes() -> PackedInt32Array:
	return rows[0]


func boss_id() -> int:
	return rows[rows.size() - 1][0]


func row_count() -> int:
	return rows.size()


## Ids of nodes with an edge into `id`.
func previous(id: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	var target := nodes[id]
	if target.row == 0:
		return result
	for other in rows[target.row - 1]:
		if id in nodes[other].next:
			result.append(other)
	return result


## Fewest fights (combat or elite) on any route from `id` to the boss, counting `id`.
func min_fights_from(id: int) -> int:
	var memo := {}
	return _min_fights(id, memo)


func _min_fights(id: int, memo: Dictionary) -> int:
	if memo.has(id):
		return memo[id]
	var n := nodes[id]
	var own := 1 if n.type == MapNode.Type.COMBAT or n.type == MapNode.Type.ELITE else 0
	var best := 0
	if not n.next.is_empty():
		best = 1 << 30
		for nxt in n.next:
			best = mini(best, _min_fights(nxt, memo))
	memo[id] = own + best
	return own + best


func min_fights_any_route() -> int:
	var best := 1 << 30
	for id in start_nodes():
		best = mini(best, min_fights_from(id))
	return best


## Count of each node type, for summaries and tests.
func type_counts() -> Dictionary:
	var counts := {}
	for n in nodes:
		counts[n.type] = counts.get(n.type, 0) + 1
	return counts
