class_name EncounterData
extends Resource
## Definition of a timed survival encounter: arena size, length and spawn ramp.
## Spawn values interpolate linearly from *_start (t = 0) to *_end (t = duration).

@export var display_name: String = "Trial Arena"
@export var duration: float = 60.0
@export var arena_size: Vector2 = Vector2(1600, 1000)
@export var enemy_types: Array[EnemyData] = []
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
