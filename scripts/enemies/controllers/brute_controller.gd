class_name BruteController
extends EnemyController
## Goblin Brute: walks in, stops and telegraphs a charge lane (tracks you, then locks),
## charges straight through other goblins for heavy damage, then is dazed: harmless,
## no knockback resistance and takes bonus damage. Charging into a wall dazes longer.
## Player response: sidestep the lane at the last moment, then punish the daze.

enum Phase { MOVE, WINDUP, CHARGE, RECOVER }

var cfg: BruteBehaviorData
var phase: Phase = Phase.MOVE
var phase_time: float = 0.0
var cooldown_left: float = 0.0
var charge_dir: Vector2 = Vector2.RIGHT
var hit_wall: bool = false
var _charge_from: Vector2
var _recover_time: float = 0.0


func _init(config: BruteBehaviorData) -> void:
	cfg = config


func setup(p_enemy: Enemy) -> void:
	super(p_enemy)
	cooldown_left = cfg.first_charge_delay


func physics_update(delta: float) -> void:
	phase_time += delta
	var target := enemy.target
	match phase:
		Phase.MOVE:
			cooldown_left -= delta
			enemy.chase(enemy.move_speed, delta)
			if is_instance_valid(target) and cooldown_left <= 0.0:
				var dist := enemy.global_position.distance_to(target.global_position)
				if dist <= cfg.trigger_range and enemy.is_on_screen() and enemy.context.is_on_screen(target.global_position):
					charge_dir = enemy.global_position.direction_to(target.global_position)
					Sfx.play(&"telegraph", 0.8)
					_enter(Phase.WINDUP)
		Phase.WINDUP:
			enemy.move_with(Vector2.ZERO, delta)
			if not is_aim_locked() and is_instance_valid(target):
				var to_target := target.global_position - enemy.global_position
				if to_target != Vector2.ZERO:
					charge_dir = to_target.normalized()
					enemy.face(charge_dir)
			if phase_time >= cfg.windup:
				_charge_from = enemy.global_position
				hit_wall = false
				enemy.set_charging(true)
				_enter(Phase.CHARGE)
		Phase.CHARGE:
			hit_wall = enemy.move_with(charge_dir * cfg.charge_speed, delta, false)
			if hit_wall or enemy.global_position.distance_to(_charge_from) >= cfg.charge_distance:
				enemy.set_charging(false)
				_recover_time = cfg.wall_stun if hit_wall else cfg.recovery
				_enter(Phase.RECOVER)
		Phase.RECOVER:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= _recover_time:
				cooldown_left = cfg.cooldown
				_enter(Phase.MOVE)


func is_aim_locked() -> bool:
	return phase == Phase.WINDUP and phase_time >= cfg.windup - cfg.aim_lock_time


func _enter(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0


func lane_half_width() -> float:
	return enemy.get_body_radius() + cfg.lane_margin


func is_vulnerable() -> bool:
	return phase == Phase.RECOVER


func contact_damage() -> float:
	match phase:
		Phase.CHARGE:
			return cfg.charge_damage
		Phase.RECOVER:
			return 0.0
	return enemy.data.contact_damage


func knockback_scale() -> float:
	match phase:
		Phase.RECOVER:
			return 1.0
		Phase.WINDUP, Phase.CHARGE:
			return 0.0
	return super()


func is_telegraphing() -> bool:
	return phase == Phase.WINDUP or phase == Phase.RECOVER


func draw_telegraph(canvas: CanvasItem) -> void:
	match phase:
		Phase.WINDUP:
			draw_lane(canvas, enemy.global_position, charge_dir, cfg.charge_distance, lane_half_width(), clampf(phase_time / cfg.windup, 0.0, 1.0), is_aim_locked())
		Phase.RECOVER:
			# Dazed: spinning stars above the head mark the safe punish window.
			var top := enemy.global_position + Vector2(0, -enemy.get_body_radius() - 10.0)
			for i in 3:
				var angle := phase_time * 6.0 + TAU * i / 3.0
				canvas.draw_circle(top + Vector2(cos(angle) * 12.0, sin(angle) * 4.0), 3.0, DAZED)


func get_danger_zones() -> Array[Dictionary]:
	match phase:
		Phase.WINDUP:
			var from := enemy.global_position
			return [segment_zone(from, from + charge_dir * cfg.charge_distance, lane_half_width())]
		Phase.CHARGE:
			var end := _charge_from + charge_dir * cfg.charge_distance
			return [segment_zone(enemy.global_position, end, lane_half_width())]
	return []


func state_name() -> String:
	return ["move", "windup", "charge", "recover"][phase]
