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

@onready var health: HealthComponent = $Health
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var telegraph: SpawnTelegraph = $SpawnTelegraph
@onready var sprite: Sprite2D = $Sprite
@onready var health_bar: EnemyHealthBar = $HealthBar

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
var _texture: Texture2D
var _flash_texture: Texture2D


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
	_texture = PlaceholderArt.enemy(data)
	_flash_texture = PlaceholderArt.enemy(data, true)
	sprite.texture = _texture
	health_bar.width = data.body_radius * 2.0
	health_bar.position = Vector2(0, -data.body_radius - 9.0)
	health.health_changed.connect(_on_health_changed)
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
			sprite.modulate.a = 1.0
		State.DEAD:
			collision_layer = 0
			collision_mask = 0
			telegraph.visible = false
			health_bar.visible = false
			velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	_state_time += delta
	_flash_left = maxf(_flash_left - delta, 0.0)
	match state:
		State.SPAWNING:
			telegraph.progress = clampf(_state_time / maxf(data.spawn_telegraph_time, 0.001), 0.0, 1.0)
			sprite.modulate.a = 0.15 + 0.35 * telegraph.progress  # faint preview of what is coming
			if _state_time >= data.spawn_telegraph_time:
				_enter_state(State.ACTIVE)
		State.ACTIVE:
			_update_chase(delta)
			_update_sprite()


## Sprite-only animation: no per-frame redraw, so goblins batch into few draw calls.
func _update_sprite() -> void:
	sprite.position.y = sin(_state_time * 12.0 + float(spawn_index))
	sprite.flip_h = _look.x < 0.0
	var wanted := _flash_texture if _flash_left > 0.0 else _texture
	if sprite.texture != wanted:
		sprite.texture = wanted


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


func _on_health_changed(current: float, maximum: float) -> void:
	health_bar.ratio = current / maximum
	health_bar.visible = current < maximum and state != State.DEAD


func _on_health_died() -> void:
	_enter_state(State.DEAD)
	remove_from_group(&"enemies")  # immediately invisible to targeting
	died.emit(self)
	queue_free()
