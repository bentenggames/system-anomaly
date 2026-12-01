class_name Enemy
extends CharacterBody2D
## Enemy body with explicit states.
##   SPAWNING: telegraph visible; cannot move, deal damage, be targeted or be hurt.
##   ACTIVE:   walks toward its target (chaser behaviour) and deals contact damage.
##   DEAD:     inert; removed at the end of the frame.
## Ranged/brute enemies (milestone 2) will add windup/attack/recovery states here.

signal died(enemy: Enemy)
signal damaged(enemy: Enemy, amount: float)

enum State { SPAWNING, ACTIVE, DEAD }

## Physics layer 3 "enemies" (bit value 4).
const ENEMY_LAYER := 4
## How fast knockback velocity fades (px/s per second).
const KNOCKBACK_DECAY := 900.0
const FLASH_TIME := 0.08
## Chasers stop pushing once this close to the target centre (plus their radius),
## which still overlaps the player's hurtbox so contact damage applies.
const STOP_DISTANCE := 10.0
const EYE_COLOR := Color("ff4d4d")

@onready var health: HealthComponent = $Health
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var telegraph: SpawnTelegraph = $SpawnTelegraph

var data: EnemyData
var target: Node2D
## Monotonic spawn order inside an encounter; used for stable target tie-breaking.
var spawn_index: int = 0
var state: State = State.SPAWNING
var move_speed: float = 0.0
var _state_time: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _flash_left: float = 0.0
var _look: Vector2 = Vector2.DOWN


## Call before adding to the tree. speed_roll in [-1, 1] applies the data's speed variance.
func setup(p_data: EnemyData, p_target: Node2D, p_spawn_index: int, speed_roll: float = 0.0) -> void:
	data = p_data
	target = p_target
	spawn_index = p_spawn_index
	move_speed = data.move_speed * (1.0 + data.move_speed_variance * clampf(speed_roll, -1.0, 1.0))


func _ready() -> void:
	if data == null:
		data = EnemyData.new()
		move_speed = data.move_speed
	var shape := CircleShape2D.new()
	shape.radius = data.body_radius
	collision_shape.shape = shape
	telegraph.radius = data.body_radius + 6.0
	health.setup(data.max_health)
	health.died.connect(_on_health_died)
	_enter_state(State.SPAWNING)


func _enter_state(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	match new_state:
		State.SPAWNING:
			collision_layer = 0
			telegraph.visible = true
			telegraph.progress = 0.0
		State.ACTIVE:
			collision_layer = ENEMY_LAYER
			telegraph.visible = false
		State.DEAD:
			collision_layer = 0
			collision_mask = 0
			telegraph.visible = false
			velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	_state_time += delta
	_flash_left = maxf(_flash_left - delta, 0.0)
	match state:
		State.SPAWNING:
			telegraph.progress = clampf(_state_time / maxf(data.spawn_telegraph_time, 0.001), 0.0, 1.0)
			if _state_time >= data.spawn_telegraph_time:
				_enter_state(State.ACTIVE)
		State.ACTIVE:
			_update_chase(delta)
	queue_redraw()


func _update_chase(delta: float) -> void:
	var desired := Vector2.ZERO
	if is_instance_valid(target):
		var to_target := target.global_position - global_position
		if to_target != Vector2.ZERO:
			_look = to_target.normalized()
		if to_target.length() > data.body_radius + STOP_DISTANCE:
			desired = _look * move_speed
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	velocity = desired + _knockback
	move_and_slide()


## Skips the spawn telegraph (used by tests and future scripted summons).
func activate_now() -> void:
	if state == State.SPAWNING:
		_enter_state(State.ACTIVE)


func is_targetable() -> bool:
	return state == State.ACTIVE


func is_damageable() -> bool:
	return state == State.ACTIVE


func can_deal_contact_damage() -> bool:
	return state == State.ACTIVE


func get_contact_damage() -> float:
	return data.contact_damage


func get_body_radius() -> float:
	return data.body_radius


## Applies damage and knockback. Returns the damage actually dealt.
func take_hit(amount: float, knockback: Vector2 = Vector2.ZERO) -> float:
	if not is_damageable():
		return 0.0
	_knockback += knockback * (1.0 - data.knockback_resistance)
	_flash_left = FLASH_TIME
	var applied := health.take_damage(amount)
	damaged.emit(self, applied)
	return applied


func _on_health_died() -> void:
	_enter_state(State.DEAD)
	remove_from_group(&"enemies")  # immediately invisible to targeting
	died.emit(self)
	queue_free()


func _draw() -> void:
	var r := data.body_radius
	var alpha := 1.0
	if state == State.SPAWNING:
		alpha = 0.15 + 0.35 * telegraph.progress  # faint preview of what is coming
	var body := Color.WHITE if _flash_left > 0.0 else data.body_color
	var outline := data.outline_color
	var bob := sin(_state_time * 12.0 + float(spawn_index)) * 1.0 if state == State.ACTIVE else 0.0

	draw_set_transform(Vector2(0, r * 0.8), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.3 * alpha))
	draw_set_transform(Vector2(0, bob))
	# Pointed ears drawn first so the head overlaps their base.
	for side: float in [-1.0, 1.0]:
		var ear := PackedVector2Array([
			Vector2(side * r * 0.45, -r * 0.55),
			Vector2(side * r * 1.35, -r * 0.95),
			Vector2(side * r * 0.85, -r * 0.1),
		])
		draw_colored_polygon(ear, Color(body.darkened(0.25), alpha))
		var ear_outline := ear.duplicate()
		ear_outline.append(ear[0])
		draw_polyline(ear_outline, Color(outline, alpha), 1.5)
	draw_circle(Vector2.ZERO, r + 1.5, Color(outline, alpha))
	draw_circle(Vector2.ZERO, r, Color(body, alpha))
	var eye_shift := _look * 3.0
	draw_circle(Vector2(-4, -1) + eye_shift, 2.2, Color(EYE_COLOR, alpha))
	draw_circle(Vector2(4, -1) + eye_shift, 2.2, Color(EYE_COLOR, alpha))
	draw_set_transform(Vector2.ZERO)

	if state == State.ACTIVE and health.current < health.max_health:
		var width := r * 2.0
		var bar := Rect2(Vector2(-r, -r - 9.0), Vector2(width, 3.0))
		draw_rect(bar, Color(0, 0, 0, 0.7))
		draw_rect(Rect2(bar.position, Vector2(width * health.ratio(), 3.0)), Color("ff6b5a"))
