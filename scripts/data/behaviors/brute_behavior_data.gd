class_name BruteBehaviorData
extends EnemyBehaviorData
## Goblin Brute: walks in, telegraphs a straight charge lane, charges, then is dazed
## (vulnerable and harmless) for a moment. Charging into a wall dazes it longer.

## Starts a charge when the player is within this distance (and on screen).
@export var trigger_range: float = 320.0
@export var cooldown: float = 3.2
@export var first_charge_delay: float = 1.0
@export var windup: float = 0.95
## The lane stops tracking the player for the last part of the windup.
@export var aim_lock_time: float = 0.4
@export var charge_speed: float = 560.0
@export var charge_distance: float = 380.0
@export var charge_damage: float = 26.0
## Extra width added to the brute's body diameter for the telegraphed lane.
@export var lane_margin: float = 10.0
## Dazed time after a charge (vulnerable, no contact damage).
@export var recovery: float = 1.5
## Dazed time when the charge ends against a wall.
@export var wall_stun: float = 2.4


func create_controller() -> EnemyController:
	return BruteController.new(self)
