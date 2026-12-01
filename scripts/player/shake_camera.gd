class_name ShakeCamera
extends Camera2D
## Player camera with small trauma-based screen shake.

const MAX_OFFSET := 9.0
## Trauma lost per second.
const DECAY := 2.4

var _trauma: float = 0.0
var _rng := RandomNumberGenerator.new()


## amount is 0..1; repeated calls stack up to 1.
func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func set_limits_rect(rect: Rect2) -> void:
	limit_left = floori(rect.position.x)
	limit_top = floori(rect.position.y)
	limit_right = ceili(rect.end.x)
	limit_bottom = ceili(rect.end.y)


func _process(delta: float) -> void:
	if _trauma <= 0.0:
		offset = Vector2.ZERO
		return
	_trauma = maxf(_trauma - DECAY * delta, 0.0)
	var strength := _trauma * _trauma  # squared feels better than linear
	offset = Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * MAX_OFFSET * strength
