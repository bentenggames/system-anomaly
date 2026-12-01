class_name Enemy
extends CharacterBody2D
## Enemy body: lifecycle, health, hits, knockback, damage over time and the sprite.
##   SPAWNING: telegraph visible; cannot move, deal damage, be targeted or be hurt.
##   ACTIVE:   its controller (EnemyBehaviorData -> EnemyController) moves and attacks.
##   DEAD:     inert; removed at the end of the frame.
## Archetype logic (chase, archer, brute, Goblin King) lives in the controllers.

signal died(enemy: Enemy)
## source: &"bolt", &"chain", &"burst", &"burn", &"poison", &"explosion", &"shockwave", ...
signal damaged(enemy: Enemy, amount: float, source: StringName)

enum State { SPAWNING, ACTIVE, DEAD }

## Physics layer 1 "world" and layer 3 "enemies" (bit values).
const WORLD_LAYER := 1
const ENEMY_LAYER := 4
## How fast knockback velocity fades (px/s per second).
const KNOCKBACK_DECAY := 900.0
const FLASH_TIME := 0.08
## Chasers stop pushing once this close to the target centre (plus their radius),
## which still overlaps the player's hurtbox so contact damage applies.
const STOP_DISTANCE := 10.0
const BURN_TINT := Color(1.0, 0.72, 0.5)
const POISON_TINT := Color(0.7, 1.0, 0.55)
const VULNERABLE_TINT := Color(1.3, 1.2, 0.65)

@onready var health: HealthComponent = $Health
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var telegraph: SpawnTelegraph = $SpawnTelegraph
@onready var sprite: Sprite2D = $Sprite
@onready var health_bar: EnemyHealthBar = $HealthBar
@onready var attack_telegraph: AttackTelegraph = $AttackTelegraph

var data: EnemyData
var target: Player
var context: CombatContext
var controller: EnemyController
## Monotonic spawn order inside an encounter; used for stable target tie-breaking.
var spawn_index: int = 0
var state: State = State.SPAWNING
var move_speed: float = 0.0
var status := StatusEffects.new()
## Source of the most recent damage (decides e.g. whether a kill may explode).
var last_damage_source: StringName = &""
var _state_time: float = 0.0
var _knockback: Vector2 = Vector2.ZERO
var _flash_left: float = 0.0
var _look: Vector2 = Vector2.DOWN
var _texture: Texture2D
var _flash_texture: Texture2D


## Call before adding to the tree. speed_roll in [-1, 1] applies the data's speed variance.
func setup(p_data: EnemyData, p_target: Player, p_spawn_index: int, speed_roll: float = 0.0, p_context: CombatContext = null) -> void:
	data = p_data
	target = p_target
	spawn_index = p_spawn_index
	context = p_context
	move_speed = data.move_speed * (1.0 + data.move_speed_variance * clampf(speed_roll, -1.0, 1.0))


func _ready() -> void:
	if data == null:
		data = EnemyData.new()
		move_speed = data.move_speed
	if context == null:
		context = CombatContext.new()
		context.player = target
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
	controller = data.behavior.create_controller() if data.behavior != null else EnemyController.new()
	controller.setup(self)
	attack_telegraph.controller = controller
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
			attack_telegraph.active = false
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
			controller.physics_update(delta)
			if state == State.ACTIVE:
				_apply_status(delta)
			if state == State.ACTIVE:
				_update_sprite()
				attack_telegraph.active = controller.is_telegraphing()


## Walks toward the target at `speed`, stopping when touching it.
func chase(speed: float, delta: float) -> void:
	var desired := Vector2.ZERO
	if is_instance_valid(target):
		var to_target := target.global_position - global_position
		if to_target != Vector2.ZERO:
			_look = to_target.normalized()
		if to_target.length() > data.body_radius + STOP_DISTANCE:
			desired = _look * speed
	move_with(desired, delta)


## Moves with `desired` velocity (+ fading knockback). Returns true if it hit a wall.
func move_with(desired: Vector2, delta: float, use_knockback: bool = true) -> bool:
	_knockback = _knockback.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	velocity = desired + (_knockback if use_knockback else Vector2.ZERO)
	move_and_slide()
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_collider() is StaticBody2D:
			return true
	return false


func face(direction: Vector2) -> void:
	if direction != Vector2.ZERO:
		_look = direction.normalized()


## Charging enemies pass through other enemies (only walls stop them).
func set_charging(charging: bool) -> void:
	collision_mask = WORLD_LAYER if charging else WORLD_LAYER | ENEMY_LAYER


## True if the enemy is at least `margin` px inside the visible area.
func is_on_screen(margin: float = CombatContext.ATTACK_MARGIN) -> bool:
	return context.is_on_screen(global_position, margin)


## Skips the spawn telegraph (used by tests and the boss intro).
func activate_now() -> void:
	if state == State.SPAWNING:
		_enter_state(State.ACTIVE)


func is_targetable() -> bool:
	return state == State.ACTIVE


func is_damageable() -> bool:
	return state == State.ACTIVE


func is_vulnerable() -> bool:
	return state == State.ACTIVE and controller.is_vulnerable()


func can_deal_contact_damage() -> bool:
	return state == State.ACTIVE and controller.contact_damage() > 0.0


func get_contact_damage() -> float:
	return controller.contact_damage()


func get_body_radius() -> float:
	return data.body_radius


## Applies damage (x vulnerability bonus) and knockback. Returns the damage dealt.
func take_hit(amount: float, knockback: Vector2 = Vector2.ZERO, source: StringName = &"hit") -> float:
	if not is_damageable():
		return 0.0
	if controller.is_vulnerable():
		amount *= data.vulnerable_damage_multiplier
	_knockback += knockback * controller.knockback_scale()
	if source != &"burn" and source != &"poison":
		_flash_left = FLASH_TIME
	last_damage_source = source
	var applied := health.take_damage(amount)
	damaged.emit(self, applied, source)
	return applied


func _apply_status(delta: float) -> void:
	var due := status.update(delta)
	if due.x > 0.0:
		take_hit(due.x, Vector2.ZERO, &"burn")
	if due.y > 0.0 and state == State.ACTIVE:
		take_hit(due.y, Vector2.ZERO, &"poison")


## Sprite-only animation: no per-frame redraw, so enemies batch into few draw calls.
func _update_sprite() -> void:
	sprite.position.y = sin(_state_time * 12.0 + float(spawn_index))
	sprite.flip_h = _look.x < 0.0
	var wanted := _flash_texture if _flash_left > 0.0 else _texture
	if sprite.texture != wanted:
		sprite.texture = wanted
	var tint := Color.WHITE
	if status.is_burning():
		tint *= BURN_TINT
	if status.is_poisoned():
		tint *= POISON_TINT
	if controller.is_vulnerable():
		tint *= VULNERABLE_TINT
	sprite.modulate = tint


func _on_health_changed(current: float, maximum: float) -> void:
	health_bar.ratio = current / maximum
	health_bar.visible = not data.is_boss and current < maximum and state != State.DEAD


func _on_health_died() -> void:
	_enter_state(State.DEAD)
	remove_from_group(&"enemies")  # immediately invisible to targeting
	died.emit(self)
	queue_free()
