class_name CharacterState
extends RefCounted
## The permanent adventurer (character layer of the save): level, XP, spendable gold,
## the talent, owned items, the equipped weapon and lifetime statistics.
## Only Settlement (banking an ended expedition) and the town (shop, equipment) change
## it. Combat never does. Plain values, so it serialises directly to JSON.

const STAT_KEYS: Array[String] = ["expeditions", "victories", "extractions", "defeats"]

var level: int = 1
## XP toward the next level.
var xp: int = 0
## Every XP point ever banked (statistics; also used by the schema 1 migration).
var total_xp: int = 0
var gold: int = 0
var talent: StringName = &""
## Owned items (weapons and skills) in the order they were gained.
var items: Array[StringName] = []
## The single gear slot: the equipped weapon's id.
var weapon: StringName = &""
var stats: Dictionary = {"expeditions": 0, "victories": 0, "extractions": 0, "defeats": 0}


## A new level-1 character with the starting talent and weapon.
static func create(config: CharacterConfig) -> CharacterState:
	var character := CharacterState.new()
	if config.starting_talent != null:
		character.talent = config.starting_talent.id
	if config.starting_weapon != null:
		character.items.append(config.starting_weapon.id)
		character.weapon = config.starting_weapon.id
	return character


## Adds banked XP and applies level-ups. Returns the number of levels gained.
func add_xp(amount: int, config: CharacterConfig) -> int:
	amount = maxi(amount, 0)
	total_xp += amount
	xp += amount
	return apply_level_ups(config)


## Converts stored XP into levels while it reaches the next threshold.
func apply_level_ups(config: CharacterConfig) -> int:
	var gained := 0
	while level < config.max_level and xp >= config.xp_for_next_level(level):
		xp -= config.xp_for_next_level(level)
		level += 1
		gained += 1
	return gained


func owns(id: StringName) -> bool:
	return id in items


## Items whose bonuses apply: the equipped weapon plus every learned skill.
func active_item_ids(config: CharacterConfig) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in items:
		var item := config.item(id)
		if item == null:
			continue
		if item.kind == ShopItemData.Kind.SKILL or id == weapon:
			ids.append(id)
	return ids


func loadout(config: CharacterConfig) -> Loadout:
	return Loadout.build(config, level, talent, active_item_ids(config))


func to_dict() -> Dictionary:
	return {"level": level, "xp": xp, "total_xp": total_xp, "gold": gold, "talent": String(talent),
		"items": Array(items).map(func(id: StringName) -> String: return String(id)), "weapon": String(weapon), "stats": stats.duplicate()}


## Builds a character from saved values. Returns null and fills `errors` when invalid.
static func from_dict(data: Variant, errors: PackedStringArray) -> CharacterState:
	if not data is Dictionary:
		errors.append("character is not an object")
		return null
	var dict: Dictionary = data
	var result := CharacterState.new()
	for key: String in ["level", "xp", "total_xp", "gold"]:
		var v: Variant = dict.get(key)
		if not _is_whole(v) or int(v) < (1 if key == "level" else 0):
			errors.append("character.%s invalid (%s)" % [key, v])
			return null
	result.level = int(dict["level"])
	result.xp = int(dict["xp"])
	result.total_xp = int(dict["total_xp"])
	result.gold = int(dict["gold"])
	var talent_in: Variant = dict.get("talent", "")
	var weapon_in: Variant = dict.get("weapon", "")
	var items_in: Variant = dict.get("items", [])
	if not talent_in is String or not weapon_in is String or not items_in is Array:
		errors.append("character talent, weapon or items have the wrong type")
		return null
	result.talent = StringName(talent_in)
	for id: Variant in items_in:
		if not id is String or String(id) == "":
			errors.append("character.items contains an invalid id")
			return null
		if not StringName(id) in result.items:
			result.items.append(StringName(id))
	result.weapon = StringName(weapon_in)
	if result.weapon != &"" and not result.owns(result.weapon):
		errors.append("equipped weapon %s is not owned" % weapon_in)
		return null
	var stats_in: Variant = dict.get("stats", {})
	if not stats_in is Dictionary:
		errors.append("character.stats is not an object")
		return null
	for key in STAT_KEYS:
		var v: Variant = stats_in.get(key, 0)
		if not _is_whole(v) or int(v) < 0:
			errors.append("character.stats.%s invalid" % key)
			return null
		result.stats[key] = int(v)
	return result


## JSON numbers arrive as floats; accept whole numbers only.
static func _is_whole(v: Variant) -> bool:
	return v is int or (v is float and is_finite(v) and float(v) == floorf(v))
