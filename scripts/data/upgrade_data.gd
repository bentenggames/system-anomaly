class_name UpgradeData
extends Resource
## A temporary expedition upgrade. Effects are stat modifiers applied once per stack;
## the combat code turns stats such as chain_count or burn_dps into mechanics.

enum Rarity { COMMON, UNCOMMON, RARE }

@export var id: StringName
@export var display_name: String = ""
## Shown on the reward card. Describes one stack.
@export_multiline var description: String = ""
@export var rarity: Rarity = Rarity.COMMON
## How many times it can be taken. Maxed upgrades are no longer offered.
@export var max_stacks: int = 1
@export var modifiers: Array[StatModifierData] = []
## Health restored immediately when taken.
@export var heal_on_pick: float = 0.0


static func rarity_name(value: Rarity) -> String:
	return ["Common", "Uncommon", "Rare"][value]


static func rarity_color(value: Rarity) -> Color:
	return [Color("c8ccd8"), Color("59d0ff"), Color("ffb14a")][value]
