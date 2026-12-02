class_name SpawnEntry
extends Resource
## One row of an encounter's spawn table.

@export var enemy: EnemyData
## Relative chance among the entries that are currently allowed.
@export var weight: float = 1.0
## Seconds into the encounter before this enemy can appear.
@export var unlock_time: float = 0.0
## Maximum of this enemy alive at once (0 = no separate cap).
@export var max_alive: int = 0
