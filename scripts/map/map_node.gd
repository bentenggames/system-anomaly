class_name MapNode
extends RefCounted
## One node of a generated dungeon map.

enum Type { COMBAT, ELITE, TREASURE, EVENT, MERCHANT, REST, EXTRACTION, BOSS }

const TYPE_NAMES := ["Fight", "Elite", "Treasure", "Mystery", "Merchant", "Rest", "Exit", "Boss"]

var id: int = 0
var row: int = 0
## Index within its row (left to right).
var column: int = 0
## Horizontal position, 0..1, for drawing.
var x: float = 0.5
var type: Type = Type.COMBAT
## Encounter for COMBAT, ELITE and BOSS nodes.
var encounter: EncounterData
## Ids of nodes in the next row this node connects to.
var next: PackedInt32Array = PackedInt32Array()
## Deterministic seed for everything rolled at this node (rewards, events, stock).
var node_seed: int = 0


func is_fight() -> bool:
	return type == Type.COMBAT or type == Type.ELITE or type == Type.BOSS


func type_name() -> String:
	return TYPE_NAMES[type]
