class_name PlayerData
extends Resource
## Base tuning for the player character.
## Edit res://data/player/player_default.tres instead of changing code.

@export_group("Health")
@export var max_health: float = 100.0
## Seconds of invulnerability after any hit. This is the contact-damage cooldown:
## overlapping enemies cannot deal damage again until it expires.
@export var hurt_invulnerability: float = 0.6

@export_group("Movement")
@export var move_speed: float = 200.0
## Upper clamp for move speed after future bonuses (design: cap movement speed).
@export var max_move_speed: float = 320.0
## Pixels per second squared. High values make starting/stopping feel snappy.
@export var acceleration: float = 2400.0
@export var deceleration: float = 3200.0

@export_group("Dash")
@export var dash_speed: float = 900.0
@export var dash_duration: float = 0.14
## Invulnerability window measured from the start of the dash.
@export var dash_invulnerability: float = 0.25
@export var dash_cooldown: float = 3.0
## A dash pressed up to this many seconds before it is ready still fires.
@export var dash_input_buffer: float = 0.12
## Upgrades may not cut cooldowns below this fraction of their base value.
@export var min_cooldown_fraction: float = 0.5
## Radius of the Shockwave Dash upgrade's blast at the dash start.
@export var dash_shockwave_radius: float = 80.0
@export var dash_shockwave_knockback: float = 300.0

@export_group("Pickups")
## XP orbs inside this radius fly to the player.
@export var pickup_radius: float = 110.0
