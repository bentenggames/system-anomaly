class_name ExpeditionData
extends Resource
## A dungeon: its generated map rules, encounter pools, boss, events, upgrade pool
## and reward/price tuning. One expedition is one trip through one generated map.

@export var id: StringName = &"goblin_caverns"
@export var display_name: String = "Goblin Caverns"
## Difficulty rank shown in the town's dungeon list (F is the lowest).
@export var rank: String = "F"
@export var map_config: MapConfig

@export_group("Encounters")
## Regular fights, easiest first. Deeper rows draw from later entries.
@export var combat_pool: Array[EncounterData] = []
@export var elite_pool: Array[EncounterData] = []
@export var boss_encounter: EncounterData
@export var events: Array[MysteryEventData] = []

@export_group("Upgrades")
@export var upgrade_pool: Array[UpgradeData] = []
@export var offer_count: int = 3
## Relative offer weight per rarity: common, uncommon, rare.
@export var rarity_weights: PackedFloat32Array = PackedFloat32Array([60.0, 30.0, 12.0])
## Elite rewards, treasure and rest training lean toward rarer upgrades.
@export var elite_rarity_weights: PackedFloat32Array = PackedFloat32Array([25.0, 45.0, 30.0])

@export_group("Healing")
## Fraction of max health restored after every won fight (health otherwise carries over).
@export var heal_on_clear_fraction: float = 0.1
## Rest stop "Rest" option.
@export var rest_heal_fraction: float = 0.35

@export_group("Rewards")
@export var combat_gold: Vector2i = Vector2i(14, 22)
@export var elite_gold: Vector2i = Vector2i(38, 50)
@export var treasure_gold: Vector2i = Vector2i(25, 40)
@export var boss_gold: int = 100

@export_group("Merchant")
## Upgrade price by rarity: common, uncommon, rare.
@export var merchant_prices: PackedInt32Array = PackedInt32Array([35, 55, 85])
@export var merchant_offers: int = 3
@export var merchant_heal_price: int = 30
@export var merchant_heal_fraction: float = 0.3
