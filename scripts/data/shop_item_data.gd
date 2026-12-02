class_name ShopItemData
extends Resource
## A permanent item bought in town with banked gold. Never lost on death.
##   WEAPON: equipment for the single weapon slot; only the equipped one applies.
##   SKILL: a permanent skill upgrade; always applies once learned.
## Modifiers use the same StatSheet maths as expedition upgrades.

enum Kind { WEAPON, SKILL }

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var kind: Kind = Kind.WEAPON
@export var price: int = 0
@export var modifiers: Array[StatModifierData] = []


static func kind_name(value: Kind) -> String:
	return ["Weapon", "Skill"][value]
