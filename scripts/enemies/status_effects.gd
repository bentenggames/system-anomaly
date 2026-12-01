class_name StatusEffects
extends RefCounted
## Damage over time on an enemy, dealt in TICK-second ticks.
##   Burn:   re-applying refreshes the duration; the strongest burn wins.
##           Good against crowds (every hit ignites).
##   Poison: every hit adds a stack (up to a cap) and refreshes the duration.
##           Ramps up on tough single targets (brutes, the king).

const TICK := 0.5

var burn_dps: float = 0.0
var burn_left: float = 0.0
var poison_stacks: int = 0
var poison_dps_per_stack: float = 0.0
var poison_left: float = 0.0
var _tick_left: float = TICK


func apply_burn(dps: float, duration: float) -> void:
	if not is_active():
		_tick_left = TICK
	burn_dps = maxf(burn_dps, dps)
	burn_left = maxf(burn_left, duration)


func apply_poison(dps_per_stack: float, max_stacks: int, duration: float) -> void:
	if not is_active():
		_tick_left = TICK
	poison_stacks = mini(poison_stacks + 1, max_stacks)
	poison_dps_per_stack = maxf(poison_dps_per_stack, dps_per_stack)
	poison_left = duration


func is_burning() -> bool:
	return burn_left > 0.0


func is_poisoned() -> bool:
	return poison_left > 0.0 and poison_stacks > 0


func is_active() -> bool:
	return is_burning() or is_poisoned()


## Advances timers. Returns damage due this step: x = burn, y = poison.
func update(delta: float) -> Vector2:
	if not is_active():
		return Vector2.ZERO
	var due := Vector2.ZERO
	_tick_left -= delta
	while _tick_left <= 0.0:
		_tick_left += TICK
		if burn_left > 0.0:
			due.x += burn_dps * TICK
		if poison_left > 0.0:
			due.y += poison_stacks * poison_dps_per_stack * TICK
	burn_left = maxf(burn_left - delta, 0.0)
	if burn_left <= 0.0:
		burn_dps = 0.0
	poison_left = maxf(poison_left - delta, 0.0)
	if poison_left <= 0.0:
		poison_stacks = 0
	return due
