class_name ExpeditionData
extends Resource
## A short sequence of encounters ending in a boss, plus the upgrade pool offered
## between rooms. (The branching dungeon map replaces the fixed sequence later.)

@export var display_name: String = "Goblin Caverns"
@export var encounters: Array[EncounterData] = []
@export var upgrade_pool: Array[UpgradeData] = []
@export var offer_count: int = 3
## Relative offer weight per rarity: common, uncommon, rare.
@export var rarity_weights: PackedFloat32Array = PackedFloat32Array([60.0, 30.0, 12.0])
## Fraction of max health restored after clearing a room (health otherwise carries over).
@export var heal_on_clear_fraction: float = 0.2
