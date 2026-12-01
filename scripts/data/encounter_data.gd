class_name EncounterData
extends Resource
## Definition of one encounter. Regular rooms are survived until `duration` runs out;
## boss rooms (boss set) are won by killing the boss and have no time limit.
## Spawn values interpolate linearly from *_start (t = 0) to *_end (t = duration).

@export var display_name: String = "Trial Arena"
@export var duration: float = 60.0
@export var arena_size: Vector2 = Vector2(1600, 1000)
## Weighted enemy table for timed spawns. Empty disables timed spawning.
@export var spawn_table: Array[SpawnEntry] = []
## If set, this is a boss room: the boss spawns at the start and killing it wins.
@export var boss: EnemyData
## Start positions as fractions of the arena size.
@export var player_start: Vector2 = Vector2(0.5, 0.5)
@export var boss_start: Vector2 = Vector2(0.5, 0.25)
## Enemies spawned immediately when the encounter starts.
@export var initial_enemies: int = 3

@export_group("Spawn ramp")
@export var spawn_interval_start: float = 1.5
@export var spawn_interval_end: float = 0.6
@export var batch_size_start: int = 1
@export var batch_size_end: int = 3
@export var max_alive_start: int = 8
@export var max_alive_end: int = 40

@export_group("Spawn placement")
## Enemies never spawn closer than this to the player.
@export var min_spawn_distance: float = 380.0
## Spawns stay this far inside the arena walls.
@export var spawn_margin: float = 48.0
## 0 = new random seed every run; any other value makes spawns reproducible.
@export var random_seed: int = 0
