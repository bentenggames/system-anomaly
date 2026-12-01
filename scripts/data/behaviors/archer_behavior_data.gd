class_name ArcherBehaviorData
extends EnemyBehaviorData
## Goblin Archer: keeps its distance, telegraphs an aim line, then fires a slow arrow.

@export_group("Positioning")
## Backs away when the player is closer than this.
@export var min_range: float = 220.0
## Walks closer when the player is farther than this.
@export var max_range: float = 360.0
## Sideways speed (fraction of move speed) while inside the preferred band.
@export var strafe_factor: float = 0.45

@export_group("Attack")
## Only starts an attack when the player is this close (and both are on screen).
@export var attack_range: float = 460.0
@export var attack_cooldown: float = 2.6
## First shot comes this long after spawning (+ a per-archer offset up to first_shot_jitter).
@export var first_shot_delay: float = 1.0
@export var first_shot_jitter: float = 1.2
@export var windup: float = 0.8
## The aim stops tracking for the last part of the windup, so a sidestep dodges.
@export var aim_lock_time: float = 0.35
@export var recovery: float = 0.45

@export_group("Arrow")
@export var projectile_speed: float = 270.0
@export var projectile_damage: float = 8.0
@export var projectile_range: float = 620.0
@export var projectile_radius: float = 5.0
## Length of the aim line shown during the windup.
@export var telegraph_length: float = 360.0


func create_controller() -> EnemyController:
	return ArcherController.new(self)
