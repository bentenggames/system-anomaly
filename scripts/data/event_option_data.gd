class_name EventOptionData
extends Resource
## One choice in a mystery event. With `chance` < 1 the outcome is rolled
## (deterministically per map node); otherwise the success effects always apply.

@export var label: String = ""
@export_multiline var hint: String = ""
## Gold required to pick this option (spent on pick).
@export var gold_cost: int = 0
@export_range(0.0, 1.0) var chance: float = 1.0

@export_group("Success")
@export_multiline var result_text: String = ""
@export var gold: int = 0
## Flat health change (negative hurts; events never reduce health below 1).
@export var health: float = 0.0
## Heal as a fraction of max health.
@export var heal_fraction: float = 0.0
## Grants a random upgrade: 0 none, 1 any rarity, 2 uncommon or better, 3 rare.
@export_range(0, 3) var upgrade_tier: int = 0

@export_group("Failure")
@export_multiline var fail_text: String = ""
@export var fail_gold: int = 0
@export var fail_health: float = 0.0
