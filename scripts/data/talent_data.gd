class_name TalentData
extends Resource
## A permanent character talent. Milestone 4 has one fixed starting talent
## (Adventurer's Instinct); unique and discovered talents come later.

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## Bonus XP from an expedition (0.1 = +10%). Applied once, to the expedition's total
## collected XP when it ends, before the settlement rules (death keeps 25% of it).
@export var xp_bonus: float = 0.0
