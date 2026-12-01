class_name Player
extends CharacterBody2D
## Player character: movement, dash, damage intake and owner of the combat loadout.
## Combat entities never touch saves or permanent progression; they only emit signals.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float)
signal died
signal dashed(direction: Vector2)

const BODY_COLOR := Color("59d0ff")
const OUTLINE_COLOR := Color("0b1a26")
const HAT_COLOR := Color("8e6cff")
const HAT_BAND_COLOR := Color("ffd54a")
const HURT_COLOR := Color("ff5a5a")
const BODY_RADIUS := 11.0
const HURT_FLASH_TIME := 0.15

@export var data: PlayerData
@export var weapon_data: WeaponData
@export var ability_data: ActiveAbilityData
## Debug/testing aid: ignore all incoming damage.
@export var debug_invulnerable: bool = false

@onready var health: HealthComponent = $Health
@onready var hurtbox: Area2D = $Hurtbox
@onready var auto_weapon: AutoWeapon = $AutoWeapon
@onready var active_ability: AreaBlastAbility = $ActiveAbility
@onready var camera: ShakeCamera = $Camera

var stats := StatSheet.new()
var dash_cooldown := Cooldown.new()
## When false, keyboard/mouse input is ignored (e.g. after the encounter ends).
var input_enabled: bool = true
## Last non-zero movement direction; dashes go this way when no key is held.
var facing: Vector2 = Vector2.RIGHT
var effects_parent: Node

var _hurt_invuln_left: float = 0.0
var _dash_invuln_left: float = 0.0
var _dash_time_left: float = 0.0
var _dash_direction: Vector2 = Vector2.RIGHT
var _dash_buffer_left: float = 0.0
var _hurt_flash_left: float = 0.0
var _anim_time: float = 0.0


func _ready() -> void:
	_build_stats()
	dash_cooldown.duration = data.dash_cooldown
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_health_died)
	health.setup(stats.get_value(StatSheet.MAX_HEALTH))
	auto_weapon.setup(self, weapon_data)
	active_ability.setup(self, ability_data)


func _build_stats() -> void:
	stats.set_base(StatSheet.MAX_HEALTH, data.max_health)
	stats.set_base(StatSheet.MOVE_SPEED, data.move_speed)
	stats.set_limits(StatSheet.MOVE_SPEED, 0.0, data.max_move_speed)
	stats.set_base(StatSheet.AUTO_DAMAGE, weapon_data.damage)
	stats.set_base(StatSheet.ATTACK_SPEED, 1.0)
	stats.set_limits(StatSheet.ATTACK_SPEED, 0.1, 5.0)


## Connects the player to the encounter's node layers for projectiles and effects.
func attach_to_world(projectile_parent: Node, p_effects_parent: Node) -> void:
	effects_parent = p_effects_parent
	auto_weapon.projectile_parent = projectile_parent
	active_ability.effects_parent = p_effects_parent


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_flash_left = maxf(_hurt_flash_left - delta, 0.0)
	queue_redraw()
	if is_dead():
		velocity = Vector2.ZERO
		return

	dash_cooldown.tick(delta)
	_hurt_invuln_left = maxf(_hurt_invuln_left - delta, 0.0)
	_dash_invuln_left = maxf(_dash_invuln_left - delta, 0.0)

	var move_input := read_move_input()
	if move_input != Vector2.ZERO:
		facing = move_input.normalized()
	if input_enabled and Input.is_action_just_pressed(&"dash"):
		request_dash()
	if _dash_buffer_left > 0.0:
		_try_start_dash(move_input)
		# Age the buffer after trying, so the full window is usable.
		_dash_buffer_left = maxf(_dash_buffer_left - delta, 0.0)

	var dash_ended_this_step := false
	if _dash_time_left > 0.0:
		# Blend the last partial step so total dash distance is identical at any tick rate.
		var dash_part := minf(_dash_time_left, delta)
		_dash_time_left -= dash_part
		var blended := (dash_part * data.dash_speed + (delta - dash_part) * get_move_speed()) / delta
		velocity = _dash_direction * blended
		dash_ended_this_step = _dash_time_left <= 0.0
	else:
		velocity = compute_velocity(velocity, move_input, get_move_speed(), data.acceleration, data.deceleration, delta)
	move_and_slide()
	if dash_ended_this_step:
		# Leave the dash at run speed so control returns without a hard stop.
		velocity = _dash_direction * get_move_speed()

	if input_enabled and Input.is_action_just_pressed(&"ability_active"):
		active_ability.try_activate(get_global_mouse_position())
	_apply_contact_damage()


## Movement input as a vector of length <= 1. Diagonals are normalized by get_vector.
func read_move_input() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")


## Pure velocity step used by the player; frame-rate independent via delta.
static func compute_velocity(current: Vector2, input_dir: Vector2, max_speed: float, accel: float, decel: float, delta: float) -> Vector2:
	if input_dir == Vector2.ZERO:
		return current.move_toward(Vector2.ZERO, decel * delta)
	return current.move_toward(input_dir.limit_length(1.0) * max_speed, accel * delta)


## Queues a dash. It fires immediately if ready, or within the input buffer window.
func request_dash() -> void:
	if not input_enabled:
		return
	_dash_buffer_left = maxf(data.dash_input_buffer, 0.0001)


func _try_start_dash(move_input: Vector2) -> void:
	if _dash_time_left > 0.0 or not dash_cooldown.is_ready():
		return
	_dash_buffer_left = 0.0
	_dash_direction = move_input.normalized() if move_input != Vector2.ZERO else facing
	_dash_time_left = data.dash_duration
	_dash_invuln_left = data.dash_invulnerability
	dash_cooldown.start()
	Fx.ring(effects_parent, global_position, BODY_COLOR, 6.0, 22.0, 0.25, 2.0)
	_spawn_dash_ghosts()
	dashed.emit(_dash_direction)


func _spawn_dash_ghosts() -> void:
	# Afterimages along the dash path; purely visual.
	var distance := data.dash_speed * data.dash_duration
	for i in 4:
		var t := float(i) / 4.0
		Fx.ghost(effects_parent, global_position + _dash_direction * distance * t, BODY_RADIUS, Color(BODY_COLOR, 0.35), 0.18 + 0.04 * i)


func _apply_contact_damage() -> void:
	if is_invulnerable():
		return
	for body in hurtbox.get_overlapping_bodies():
		var enemy := body as Enemy
		if enemy != null and enemy.can_deal_contact_damage():
			take_damage(enemy.get_contact_damage())
			return


## Applies damage unless invulnerable. Returns the amount actually taken.
func take_damage(amount: float) -> float:
	if is_dead() or is_invulnerable() or amount <= 0.0:
		return 0.0
	var applied := health.take_damage(amount)
	_hurt_invuln_left = data.hurt_invulnerability
	_hurt_flash_left = HURT_FLASH_TIME
	camera.shake(0.45)
	Fx.ring(effects_parent, global_position, HURT_COLOR, 8.0, 30.0, 0.25, 3.0)
	damaged.emit(applied)
	return applied


func is_dead() -> bool:
	return health.is_dead()


func is_invulnerable() -> bool:
	return debug_invulnerable or _hurt_invuln_left > 0.0 or _dash_invuln_left > 0.0


func is_dashing() -> bool:
	return _dash_time_left > 0.0


func can_attack() -> bool:
	return not is_dead() and input_enabled


func get_move_speed() -> float:
	return stats.get_value(StatSheet.MOVE_SPEED)


func get_pickup_radius() -> float:
	return data.pickup_radius


func _on_health_changed(current: float, maximum: float) -> void:
	health_changed.emit(current, maximum)


func _on_health_died() -> void:
	input_enabled = false
	_dash_time_left = 0.0
	died.emit()


func _draw() -> void:
	var alpha := 1.0
	if is_dead():
		alpha = 0.35
	elif _hurt_invuln_left > 0.0 and fmod(_anim_time, 0.12) < 0.06:
		alpha = 0.45  # blink while protected after a hit
	var body := BODY_COLOR
	if _hurt_flash_left > 0.0:
		body = HURT_COLOR
	elif _dash_invuln_left > 0.0:
		body = BODY_COLOR.lightened(0.45)

	# Shadow.
	draw_set_transform(Vector2(0, 10), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 12.0, Color(0, 0, 0, 0.35 * alpha))
	draw_set_transform(Vector2.ZERO)
	# Robe.
	draw_circle(Vector2.ZERO, BODY_RADIUS + 1.5, Color(OUTLINE_COLOR, alpha))
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color(body, alpha))
	# Eyes look where the player is moving.
	var eye_shift := Vector2(facing.x * 3.0, maxf(facing.y, -0.3) * 2.0)
	draw_circle(Vector2(-3.5, 1.0) + eye_shift, 2.0, Color(1, 1, 1, alpha))
	draw_circle(Vector2(3.5, 1.0) + eye_shift, 2.0, Color(1, 1, 1, alpha))
	# Wizard hat: readable silhouette that separates the player from enemies.
	var hat := PackedVector2Array([Vector2(-11, -5), Vector2(11, -5), Vector2(4 + facing.x * 3.0, -27)])
	draw_colored_polygon(hat, Color(HAT_COLOR, alpha))
	draw_polyline(PackedVector2Array([hat[0], hat[2], hat[1]]), Color(OUTLINE_COLOR, alpha), 1.5)
	draw_line(Vector2(-12, -5), Vector2(12, -5), Color(OUTLINE_COLOR, alpha), 3.0)
	draw_line(Vector2(-8, -8), Vector2(8, -8), Color(HAT_BAND_COLOR, alpha), 2.0)
