class_name Player
extends CharacterBody2D
## Player character: movement, dash, damage intake and owner of the combat loadout.
## Combat entities never touch saves or permanent progression; they only emit signals.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float)
signal died
signal dashed(direction: Vector2)
signal healed(amount: float)

const BODY_COLOR := PlaceholderArt.PLAYER_BODY
const HURT_COLOR := PlaceholderArt.PLAYER_HURT
## Sprite brightness while dash invulnerability is active.
const DASH_GLOW := Color(1.6, 1.6, 1.6)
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
@onready var sprite: Sprite2D = $Sprite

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
var _texture: Texture2D
var _hurt_texture: Texture2D
var _kill_heal_pool: float = 0.0


func _ready() -> void:
	_build_stats()
	_texture = PlaceholderArt.player()
	_hurt_texture = PlaceholderArt.player(true)
	sprite.texture = _texture
	health.health_changed.connect(_on_health_changed)
	health.died.connect(_on_health_died)
	health.setup(stats.get_value(StatSheet.MAX_HEALTH))
	auto_weapon.setup(self, weapon_data)
	active_ability.setup(self, ability_data)
	_refresh_cooldowns()


## Base values and caps for every stat (upgrades add modifiers on top).
func _build_stats() -> void:
	var min_fraction := data.min_cooldown_fraction
	stats.set_base(StatSheet.MAX_HEALTH, data.max_health)
	stats.set_base(StatSheet.MOVE_SPEED, data.move_speed)
	stats.set_limits(StatSheet.MOVE_SPEED, 0.0, data.max_move_speed)
	stats.set_base(StatSheet.AUTO_DAMAGE, weapon_data.damage)
	stats.set_base(StatSheet.ATTACK_SPEED, 1.0)
	stats.set_limits(StatSheet.ATTACK_SPEED, 0.1, 3.0)
	stats.set_base(StatSheet.PROJECTILE_COUNT, 1.0)
	stats.set_limits(StatSheet.PROJECTILE_COUNT, 1.0, weapon_data.max_projectiles)
	stats.set_base(StatSheet.PIERCE, weapon_data.pierce)
	stats.set_limits(StatSheet.PIERCE, 0.0, 10.0)
	stats.set_base(StatSheet.KNOCKBACK, weapon_data.knockback)
	stats.set_base(StatSheet.CHAIN_COUNT, 0.0)
	stats.set_limits(StatSheet.CHAIN_COUNT, 0.0, 6.0)
	stats.set_base(StatSheet.DASH_COOLDOWN, data.dash_cooldown)
	stats.set_limits(StatSheet.DASH_COOLDOWN, data.dash_cooldown * min_fraction, INF)
	stats.set_base(StatSheet.ACTIVE_COOLDOWN, ability_data.cooldown)
	stats.set_limits(StatSheet.ACTIVE_COOLDOWN, ability_data.cooldown * min_fraction, INF)
	stats.set_base(StatSheet.ACTIVE_DAMAGE, ability_data.damage)
	for stat in [StatSheet.BURN_DPS, StatSheet.POISON_DPS, StatSheet.KILL_EXPLOSION_DAMAGE, StatSheet.HEAL_ON_KILL, StatSheet.DASH_SHOCKWAVE_DAMAGE]:
		stats.set_base(stat, 0.0)


## Applies expedition upgrades and carried-over health for a new room.
func apply_run_state(run: RunState) -> void:
	stats.clear_modifiers()
	UpgradeSystem.apply(stats, run.expedition.upgrade_pool, run.stacks)
	var maximum := stats.get_value(StatSheet.MAX_HEALTH)
	var start := maximum if run.health < 0.0 else run.health
	health.configure(maximum, minf(start + run.pending_heal, maximum))
	run.pending_heal = 0.0
	_refresh_cooldowns()


func _refresh_cooldowns() -> void:
	dash_cooldown.duration = stats.get_value(StatSheet.DASH_COOLDOWN)
	active_ability.cooldown.duration = stats.get_value(StatSheet.ACTIVE_COOLDOWN)


## Connects the player to the encounter's node layers for projectiles and effects.
func attach_to_world(projectile_parent: Node, p_effects_parent: Node) -> void:
	effects_parent = p_effects_parent
	auto_weapon.projectile_parent = projectile_parent
	active_ability.effects_parent = p_effects_parent


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_hurt_flash_left = maxf(_hurt_flash_left - delta, 0.0)
	_update_sprite()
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
	Sfx.play(&"dash")
	Fx.ring(effects_parent, global_position, BODY_COLOR, 6.0, 22.0, 0.25, 2.0)
	_spawn_dash_ghosts()
	var shockwave := stats.get_value(StatSheet.DASH_SHOCKWAVE_DAMAGE)
	if shockwave > 0.0:
		_dash_shockwave(shockwave)
	dashed.emit(_dash_direction)


## Shockwave Dash upgrade: damages and pushes enemies around the dash start.
func _dash_shockwave(damage: float) -> void:
	var radius := data.dash_shockwave_radius
	Fx.ring(effects_parent, global_position, BODY_COLOR, radius * 0.3, radius, 0.3, 4.0, true)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_damageable():
			continue
		var offset := enemy.global_position - global_position
		if offset.length() <= radius + enemy.get_body_radius():
			var push := offset.normalized() if offset != Vector2.ZERO else _dash_direction
			enemy.take_hit(damage, push * data.dash_shockwave_knockback, &"shockwave")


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
	Sfx.play(&"player_hurt")
	_hurt_invuln_left = data.hurt_invulnerability
	_hurt_flash_left = HURT_FLASH_TIME
	camera.shake(0.45)
	Fx.ring(effects_parent, global_position, HURT_COLOR, 8.0, 30.0, 0.25, 3.0)
	damaged.emit(applied)
	return applied


## Bloodthirst: healing per kill may be fractional; it accumulates and is paid out in
## whole points (e.g. 0.25 per kill heals 1 every 4 kills).
func heal_from_kill(amount: float) -> void:
	_kill_heal_pool += amount
	if _kill_heal_pool >= 1.0:
		var whole := floorf(_kill_heal_pool)
		_kill_heal_pool -= whole
		heal(whole)


## Restores health (clamped). Returns the amount actually healed.
func heal(amount: float) -> float:
	var applied := health.heal(amount)
	if applied > 0.0:
		Fx.text(effects_parent, global_position + Vector2(0, -26), "+%d" % ceili(applied), Color("7be07b"))
		healed.emit(applied)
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


## Visual state via texture swap and modulate only (no per-frame redraw).
func _update_sprite() -> void:
	var tint := Color.WHITE
	if is_dead():
		tint.a = 0.35
	elif _hurt_invuln_left > 0.0 and fmod(_anim_time, 0.12) < 0.06:
		tint.a = 0.45  # blink while protected after a hit
	elif _dash_invuln_left > 0.0:
		tint = DASH_GLOW
	sprite.modulate = tint
	sprite.flip_h = facing.x < 0.0
	var wanted := _hurt_texture if _hurt_flash_left > 0.0 else _texture
	if sprite.texture != wanted:
		sprite.texture = wanted
