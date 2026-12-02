class_name MapConfig
extends Resource
## Shape and content rules for a generated dungeon map (see MapGenerator).
## Rows count upward from the entrance (row 0) to the boss (row `rows`).

## Rows before the boss row. Each path visits one node per row, then the boss.
@export var rows: int = 6
@export var min_width: int = 2
@export var max_width: int = 4
## Chance of an extra (non-crossing) branch between neighbouring rows.
@export_range(0.0, 1.0) var branch_chance: float = 0.55
## Every route must contain at least this many fights (combat or elite) before the boss.
@export var min_fights_per_route: int = 3

@export_group("Node weights (rows without fixed content)")
@export var combat_weight: float = 50.0
@export var elite_weight: float = 14.0
@export var event_weight: float = 16.0
@export var treasure_weight: float = 9.0
@export var merchant_weight: float = 9.0

@export_group("Placement rules")
@export var elite_min_row: int = 2
@export var treasure_min_row: int = 1
@export var merchant_min_row: int = 2
@export var max_merchants: int = 2
## Rows that get exactly one extraction node. The row before the boss is always
## rest stops plus one extraction node.
@export var extraction_rows: PackedInt32Array = PackedInt32Array([3])
