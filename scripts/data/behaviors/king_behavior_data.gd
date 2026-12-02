class_name KingBehaviorData
extends EnemyBehaviorData
## Goblin King boss. Phase 2 starts at phase2_threshold health: faster cadence,
## double charges, double volleys, more slam zones and archer reinforcements.
## Every attack ends in a vulnerable recovery window.

@export_group("Flow")
@export var intro_time: float = 1.4
@export var phase2_threshold: float = 0.5
@export var roar_time: float = 1.0
## Walk time between attacks, phase 1 / phase 2.
@export var move_time: Vector2 = Vector2(1.4, 0.9)
@export var phase2_move_speed_multiplier: float = 1.25
## Windups and recoveries are multiplied by this in phase 2.
@export var phase2_tempo: float = 0.8
## Only starts an attack this far inside the visible area (keeps telegraphs clear of
## the screen edge and HUD); otherwise keeps walking toward the player.
@export var attack_screen_margin: float = 110.0
## Relative attack weights: charge, volley, slam, summon.
@export var attack_weights: PackedFloat32Array = PackedFloat32Array([3.0, 3.0, 3.0, 2.0])

@export_group("Royal Charge")
@export var charge_windup: float = 1.05
@export var charge_lock_time: float = 0.4
## Windup of the follow-up charge in phase 2.
@export var charge_rewindup: float = 0.75
@export var charge_speed: float = 620.0
@export var charge_distance: float = 760.0
@export var charge_damage: float = 26.0
@export var charge_recovery: float = 1.2
@export var charge_wall_stun: float = 2.2

@export_group("Radial Volley")
@export var volley_windup: float = 0.9
@export var volley_count: int = 20
## Consecutive missing projectiles that form the safe gap.
@export var volley_gap: int = 4
@export var volley_second_delay: float = 0.65
@export var volley_speed: float = 200.0
@export var volley_damage: float = 10.0
@export var volley_range: float = 900.0
@export var volley_radius: float = 7.0
@export var volley_recovery: float = 0.8

@export_group("Ground Slam")
## Number of slam zones, phase 1 / phase 2. The first is always on the player.
@export var slam_count: Vector2i = Vector2i(3, 5)
@export var slam_radius: float = 95.0
@export var slam_delay: float = 1.15
@export var slam_spread: float = 220.0
@export var slam_damage: float = 22.0
@export var slam_recovery: float = 1.0

@export_group("Summon")
@export var summon_windup: float = 0.9
@export var summon_cooldown: Vector2 = Vector2(16.0, 12.0)
@export var first_summon_delay: float = 8.0
## Reinforcements are skipped while this many adds are alive.
@export var max_adds: int = 8
@export var summon_phase1: Array[EnemyData] = []
@export var summon_phase2: Array[EnemyData] = []
@export var summon_recovery: float = 0.6


func create_controller() -> EnemyController:
	return GoblinKingController.new(self)
