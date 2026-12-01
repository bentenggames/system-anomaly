class_name StatSheet
extends RefCounted
## Single place where combat stats are calculated.
##
##   final = (base + sum(flat bonuses)) * (1 + sum(percent bonuses)), then clamped.
##
## Attack speed is a rate multiplier (1.0 = base rate, 1.15 = 15% more attacks).
## Weapons derive their interval as base_attack_interval / attack_speed.
## Ability cooldowns are durations and are not changed by attack speed.
## UI must read values from here instead of re-implementing the formula.

const MAX_HEALTH := &"max_health"
const MOVE_SPEED := &"move_speed"
const AUTO_DAMAGE := &"auto_damage"
const ATTACK_SPEED := &"attack_speed"

var _base: Dictionary[StringName, float] = {}
var _flat: Dictionary[StringName, float] = {}
var _percent: Dictionary[StringName, float] = {}
var _limits: Dictionary[StringName, Vector2] = {}


func set_base(stat: StringName, value: float) -> void:
	_base[stat] = value


## Optional clamp applied after all modifiers (x = min, y = max).
func set_limits(stat: StringName, min_value: float, max_value: float) -> void:
	_limits[stat] = Vector2(min_value, max_value)


func add_flat(stat: StringName, amount: float) -> void:
	_flat[stat] = _flat.get(stat, 0.0) + amount


## fraction 0.2 means +20%.
func add_percent(stat: StringName, fraction: float) -> void:
	_percent[stat] = _percent.get(stat, 0.0) + fraction


func clear_modifiers() -> void:
	_flat.clear()
	_percent.clear()


func get_base(stat: StringName) -> float:
	return _base.get(stat, 0.0)


func get_value(stat: StringName) -> float:
	var value: float = (_base.get(stat, 0.0) + _flat.get(stat, 0.0)) * (1.0 + _percent.get(stat, 0.0))
	if _limits.has(stat):
		var limit: Vector2 = _limits[stat]
		value = clampf(value, limit.x, limit.y)
	return value
