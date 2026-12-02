class_name EnemyData
extends Resource
## Definition of an enemy type. The scene supplies behaviour; this supplies numbers.

@export var id: StringName = &"chaser"
@export var display_name: String = "Cave Goblin"
@export var max_health: float = 20.0
@export var move_speed: float = 95.0
## Each spawned enemy gets move_speed * (1 +/- this) so crowds do not move in lockstep.
@export_range(0.0, 0.5) var move_speed_variance: float = 0.1
@export var contact_damage: float = 10.0
@export var body_radius: float = 13.0
@export var xp_value: int = 2
## Seconds the spawn telegraph is visible before the enemy can move, hurt or be hurt.
@export var spawn_telegraph_time: float = 0.7
## 0 = full knockback, 1 = immune to knockback.
@export_range(0.0, 1.0) var knockback_resistance: float = 0.0
@export var body_color: Color = Color("7cc35b")
@export var outline_color: Color = Color("1d3311")
@export var scene: PackedScene
## Placeholder look: goblin, archer, brute or king (see PlaceholderArt).
@export var sprite_kind: StringName = &"goblin"
## How the enemy moves and attacks. Null means a plain chaser.
@export var behavior: EnemyBehaviorData
## Damage taken is multiplied by this during vulnerability windows (e.g. after a charge).
@export var vulnerable_damage_multiplier: float = 1.5
## Bosses use the HUD boss bar instead of an overhead bar.
@export var is_boss: bool = false
