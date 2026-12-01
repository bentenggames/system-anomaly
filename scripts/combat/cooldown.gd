class_name Cooldown
extends RefCounted
## Delta-driven cooldown timer. Tick it from _physics_process so it is frame-rate independent.

## Below this, accumulated float error is treated as "ready" so a 3 s cooldown takes
## exactly 180 ticks at 60 Hz instead of occasionally 181.
const EPSILON := 0.00001

var duration: float = 0.0
var remaining: float = 0.0


func _init(p_duration: float = 0.0) -> void:
	duration = p_duration


func tick(delta: float) -> void:
	remaining = maxf(remaining - delta, 0.0)
	if remaining < EPSILON:
		remaining = 0.0


func is_ready() -> bool:
	return remaining <= 0.0


func start() -> void:
	remaining = duration


func reset() -> void:
	remaining = 0.0


## 1.0 right after start(), 0.0 when ready.
func ratio_remaining() -> float:
	if duration <= 0.0:
		return 0.0
	return clampf(remaining / duration, 0.0, 1.0)
