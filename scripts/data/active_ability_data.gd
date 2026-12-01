class_name ActiveAbilityData
extends Resource
## Definition of a manually triggered, mouse-targeted area ability.

@export var id: StringName = &"arcane_burst"
@export var display_name: String = "Arcane Burst"
@export var damage: float = 40.0
## Blast radius in px. Enemies whose body overlaps the circle are hit.
@export var radius: float = 90.0
@export var cooldown: float = 8.0
## The blast centre is clamped to this distance from the player.
@export var cast_range: float = 320.0
@export var knockback: float = 280.0
@export var color: Color = Color("ff9a3c")
