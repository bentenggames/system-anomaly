class_name Fx
extends RefCounted
## Fire-and-forget visual effects. All helpers ignore a null parent so gameplay code
## works without an effects layer (e.g. in tests).


## Expanding, fading ring (optionally filled).
static func ring(parent: Node, at: Vector2, color: Color, start_radius: float, end_radius: float, duration: float, width: float = 3.0, filled: bool = false) -> void:
	if parent == null:
		return
	var effect := RingEffect.new()
	effect.color = color
	effect.start_radius = start_radius
	effect.end_radius = end_radius
	effect.duration = duration
	effect.width = width
	effect.filled = filled
	NodeUtils.add_at(parent, effect, at)


## Solid circle that fades out in place (dash afterimages).
static func ghost(parent: Node, at: Vector2, radius: float, color: Color, duration: float) -> void:
	if parent == null:
		return
	var effect := RingEffect.new()
	effect.color = color
	effect.start_radius = radius
	effect.end_radius = radius
	effect.duration = duration
	effect.width = 0.0
	effect.filled = true
	effect.fill_alpha = 1.0
	NodeUtils.add_at(parent, effect, at)


## Rising, fading text (damage numbers).
static func text(parent: Node, at: Vector2, value: String, color: Color = Color.WHITE, font_size: int = 14) -> void:
	if parent == null:
		return
	var effect := FloatingText.new()
	effect.text = value
	effect.color = color
	effect.font_size = font_size
	effect.origin = at
	NodeUtils.add_at(parent, effect, at)
