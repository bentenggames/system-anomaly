class_name ArcherController
extends EnemyController
## Goblin Archer: keeps a preferred distance (backs off, approaches, strafes), then
## telegraphs a shot with an aim line. The aim locks before release, so stepping
## sideways (or dashing) dodges the slow arrow. Only attacks while on screen.
## Player response: dodge sideways, then close in (archers are slower than you).

enum Phase { MOVE, WINDUP, RECOVER }

var cfg: ArcherBehaviorData
var phase: Phase = Phase.MOVE
var phase_time: float = 0.0
var cooldown_left: float = 0.0
var aim_dir: Vector2 = Vector2.RIGHT
var _strafe_sign: float = 1.0


func _init(config: ArcherBehaviorData) -> void:
	cfg = config


func setup(p_enemy: Enemy) -> void:
	super(p_enemy)
	# Deterministic per-archer offsets so a group does not fire in unison.
	cooldown_left = cfg.first_shot_delay + fmod(enemy.spawn_index * 0.618, 1.0) * cfg.first_shot_jitter
	_strafe_sign = 1.0 if enemy.spawn_index % 2 == 0 else -1.0


func physics_update(delta: float) -> void:
	phase_time += delta
	var target := enemy.target
	if not is_instance_valid(target):
		enemy.move_with(Vector2.ZERO, delta)
		return
	var to_target := target.global_position - enemy.global_position
	var dist := maxf(to_target.length(), 0.001)
	var dir := to_target / dist
	match phase:
		Phase.MOVE:
			cooldown_left -= delta
			enemy.face(dir)
			var desired: Vector2
			if dist < cfg.min_range:
				desired = -dir * enemy.move_speed
			elif dist > cfg.max_range:
				desired = dir * enemy.move_speed
			else:
				desired = dir.orthogonal() * _strafe_sign * enemy.move_speed * cfg.strafe_factor
			if enemy.move_with(desired, delta):
				_strafe_sign = -_strafe_sign  # bumped into something: strafe the other way
			if cooldown_left <= 0.0 and dist <= cfg.attack_range and enemy.is_on_screen() and enemy.context.is_on_screen(target.global_position):
				aim_dir = dir
				Sfx.play(&"telegraph", 1.1)
				_enter(Phase.WINDUP)
		Phase.WINDUP:
			enemy.move_with(Vector2.ZERO, delta)
			if not is_aim_locked():
				aim_dir = dir
				enemy.face(dir)
			if phase_time >= cfg.windup:
				_fire()
				_enter(Phase.RECOVER)
		Phase.RECOVER:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= cfg.recovery:
				cooldown_left = cfg.attack_cooldown
				_enter(Phase.MOVE)


func is_aim_locked() -> bool:
	return phase == Phase.WINDUP and phase_time >= cfg.windup - cfg.aim_lock_time


func _fire() -> void:
	var origin := enemy.global_position + aim_dir * (enemy.get_body_radius() + 4.0)
	enemy.context.fire_projectile(origin, aim_dir, cfg.projectile_speed, cfg.projectile_damage, cfg.projectile_range, cfg.projectile_radius, &"arrow")


func _enter(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0


func is_telegraphing() -> bool:
	return phase == Phase.WINDUP


func draw_telegraph(canvas: CanvasItem) -> void:
	if phase != Phase.WINDUP:
		return
	var progress := clampf(phase_time / cfg.windup, 0.0, 1.0)
	var locked := is_aim_locked()
	var from := enemy.global_position
	var to := from + aim_dir * cfg.telegraph_length
	var color := DANGER_LOCKED if locked else DANGER
	canvas.draw_line(from, to, Color(color, 0.25 + 0.55 * progress), 4.0 if locked else 2.0)
	canvas.draw_circle(from + aim_dir * cfg.telegraph_length * progress, 3.5, Color(color, 0.9))


func get_danger_zones() -> Array[Dictionary]:
	if phase != Phase.WINDUP:
		return []
	var from := enemy.global_position
	return [segment_zone(from, from + aim_dir * cfg.projectile_range, cfg.projectile_radius + 4.0)]


func state_name() -> String:
	return ["move", "windup", "recover"][phase]
