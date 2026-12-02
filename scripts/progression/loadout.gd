class_name Loadout
extends RefCounted
## The permanent bonuses a character takes into an expedition: level growth, the
## talent, the equipped weapon and learned skills. A snapshot made when the expedition
## starts; combat only reads it. An empty Loadout is a level-1 character with no items
## (used by tests and the balance tools).

var level: int = 1
## Added to base max health (character levels).
var max_health_bonus: float = 0.0
## Added to Magic Bolt base damage (character levels).
var auto_damage_bonus: float = 0.0
var talent: TalentData
## Items whose modifiers apply: the equipped weapon and every learned skill.
var items: Array[ShopItemData] = []


## Builds the loadout for a character with `level`, `talent_id` and active `item_ids`.
## Unknown ids are skipped (data removed in a later version must not break a save).
static func build(config: CharacterConfig, p_level: int, talent_id: StringName, item_ids: Array[StringName]) -> Loadout:
	var result := Loadout.new()
	result.level = maxi(p_level, 1)
	result.max_health_bonus = config.max_health_per_level * (result.level - 1)
	result.auto_damage_bonus = config.auto_damage_per_level * (result.level - 1)
	result.talent = config.talent(talent_id)
	for id in item_ids:
		var item := config.item(id)
		if item != null and not item in result.items:
			result.items.append(item)
	return result


func xp_bonus() -> float:
	return talent.xp_bonus if talent != null else 0.0


func item_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for item in items:
		ids.append(item.id)
	return ids


## Adds every active item's modifiers to `sheet` (flat and percent, like upgrades).
func apply_items(sheet: StatSheet) -> void:
	for item in items:
		for modifier in item.modifiers:
			if modifier.flat != 0.0:
				sheet.add_flat(modifier.stat, modifier.flat)
			if modifier.percent != 0.0:
				sheet.add_percent(modifier.stat, modifier.percent)
