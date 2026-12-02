class_name HealthComponent
extends Node
## Clamped health pool. `died` is emitted exactly once; damage after death is ignored.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float)
signal died

var max_health: float = 1.0
var current: float = 1.0
var _dead: bool = false


func setup(maximum: float) -> void:
	max_health = maxf(maximum, 1.0)
	current = max_health
	_dead = false
	health_changed.emit(current, max_health)


## Changes the maximum and sets current health (clamped). Used when upgrades or
## carried-over expedition health are applied. Does not revive the dead.
func configure(maximum: float, current_value: float) -> void:
	max_health = maxf(maximum, 1.0)
	current = clampf(current_value, 0.0, max_health)
	health_changed.emit(current, max_health)


## Returns the amount actually removed (never more than the remaining health).
func take_damage(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var applied := minf(amount, current)
	current = clampf(current - amount, 0.0, max_health)
	damaged.emit(applied)
	health_changed.emit(current, max_health)
	if current <= 0.0:
		_dead = true
		died.emit()
	return applied


## Returns the amount actually restored. Dead entities cannot be healed.
func heal(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var before := current
	current = clampf(current + amount, 0.0, max_health)
	if current != before:
		health_changed.emit(current, max_health)
	return current - before


func is_dead() -> bool:
	return _dead


func ratio() -> float:
	return current / max_health
