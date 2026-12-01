class_name WeaponData
extends Resource
## Definition of an automatic weapon (Magic Bolt in the prototype).
##
## Attack speed vs. cooldown: base_attack_interval is the time between shots at
## attack speed 1.0. Final interval = base_attack_interval / attack_speed, where
## attack_speed comes from StatSheet (1.0 + bonuses). Ability cooldowns are separate.

@export var id: StringName = &"magic_bolt"
@export var display_name: String = "Magic Bolt"
@export var damage: float = 10.0
@export var base_attack_interval: float = 0.8
## Only enemies within this distance (px) are targeted.
@export var attack_range: float = 420.0
@export var projectile_speed: float = 560.0
@export var projectile_radius: float = 5.0
## Extra enemies a projectile passes through (0 = stops on first hit).
@export var pierce: int = 0
@export var knockback: float = 140.0
@export var projectile_color: Color = Color("b79bff")
@export var projectile_scene: PackedScene
