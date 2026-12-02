class_name CharacterConfig
extends Resource
## Rules for the permanent character: the level curve and growth per level, the
## starting talent and weapon, and the town shop. All values are tuning hypotheses.

@export_group("Levels")
## XP needed to go from level 1 to level 2.
@export var first_level_xp: int = 100
## Each later level needs this much more XP than the one before (100, 150, 200, ...).
@export var level_xp_increment: int = 50
@export var max_level: int = 50
## Added to base max health for every level above 1.
@export var max_health_per_level: float = 5.0
## Added to Magic Bolt base damage for every level above 1 (Arcane Burst is unchanged).
@export var auto_damage_per_level: float = 1.0

@export_group("Start")
@export var starting_talent: TalentData
## Owned and equipped when the character is created.
@export var starting_weapon: ShopItemData

@export_group("Town shop")
@export var shop_items: Array[ShopItemData] = []

@export_group("Base loadout")
## The same resources the player scene uses; the town reads them to show stats.
@export var player_data: PlayerData
@export var weapon_data: WeaponData
@export var ability_data: ActiveAbilityData


## XP needed to go from `level` to `level + 1`.
func xp_for_next_level(level: int) -> int:
	return first_level_xp + level_xp_increment * (maxi(level, 1) - 1)


## Total XP needed to reach `level` from level 1.
func total_xp_for_level(level: int) -> int:
	var total := 0
	for l in range(1, level):
		total += xp_for_next_level(l)
	return total


## Every item the character can own: the starting weapon, then the shop.
func all_items() -> Array[ShopItemData]:
	var items: Array[ShopItemData] = []
	if starting_weapon != null:
		items.append(starting_weapon)
	items.append_array(shop_items)
	return items


func item(id: StringName) -> ShopItemData:
	for entry in all_items():
		if entry.id == id:
			return entry
	return null


func talent(id: StringName) -> TalentData:
	return starting_talent if starting_talent != null and starting_talent.id == id else null
