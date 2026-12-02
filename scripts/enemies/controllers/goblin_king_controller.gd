class_name GoblinKingController
extends EnemyController
## Goblin King boss. Walks between attacks, then picks one of four telegraphed attacks
## (never the same twice in a row). Every attack ends in a vulnerable recovery where
## he is harmless and takes bonus damage. At phase2_threshold health he roars and
## enters phase 2: faster tempo, double charge, double volley, more slam zones and
## archer reinforcements. No invulnerable phases: damage always counts.
##
## Royal Charge  lane that tracks you, then locks; sidestep, bait him into a wall
##               for a longer stun.
## Radial Volley ring of slow orbs with a marked safe gap; step into the gap or dash.
## Ground Slam   circles on and around you; one escape lane is always left open.
## Summon        goblin reinforcements (capped); Arcane Burst clears them.

enum Phase { INTRO, MOVE, WINDUP, ACTION, RECOVER, ROAR }
enum Attack { CHARGE, VOLLEY, SLAM, SUMMON }

const ROYAL := Color("b66bff")
## Half-width (degrees) of the slam escape lane kept free of extra zones.
const SLAM_ESCAPE_HALF_ANGLE := 50.0

var cfg: KingBehaviorData
var phase: Phase = Phase.INTRO
var phase_time: float = 0.0
## Boss phase: 1, or 2 after the roar.
var stage: int = 1
var phase2_pending: bool = false
var attack: Attack = Attack.CHARGE
var last_attack: int = -1
var attacks_started: int = 0
var rng := RandomNumberGenerator.new()
var summon_cooldown_left: float = 0.0

var charge_dir: Vector2 = Vector2.DOWN
var charges_left: int = 0
var charge_hit_wall: bool = false
var volley_gaps: PackedFloat32Array = PackedFloat32Array()
var rings_fired: int = 0
var slam_points: PackedVector2Array = PackedVector2Array()
var summon_points: PackedVector2Array = PackedVector2Array()

var _charge_from: Vector2
var _windup_time: float = 0.0
var _recover_time: float = 0.0


func _init(config: KingBehaviorData) -> void:
	cfg = config


func setup(p_enemy: Enemy) -> void:
	super(p_enemy)
	rng.seed = 7919 + enemy.context.seed * 31 + enemy.spawn_index
	summon_cooldown_left = cfg.first_summon_delay


func tempo() -> float:
	return cfg.phase2_tempo if stage == 2 else 1.0


func physics_update(delta: float) -> void:
	phase_time += delta
	summon_cooldown_left -= delta
	if stage == 1 and not phase2_pending and enemy.health.ratio() <= cfg.phase2_threshold:
		phase2_pending = true  # roar at the next safe moment (end of the current attack)
	match phase:
		Phase.INTRO:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= cfg.intro_time:
				_enter(Phase.MOVE)
		Phase.MOVE:
			if phase2_pending:
				_start_roar()
				return
			var speed := enemy.move_speed * (cfg.phase2_move_speed_multiplier if stage == 2 else 1.0)
			enemy.chase(speed, delta)
			var move_time := cfg.move_time.y if stage == 2 else cfg.move_time.x
			if phase_time >= move_time and is_instance_valid(enemy.target) and enemy.is_on_screen(cfg.attack_screen_margin):
				start_attack(_choose_attack())
		Phase.WINDUP:
			enemy.move_with(Vector2.ZERO, delta)
			if attack == Attack.CHARGE and not is_charge_locked():
				_aim_charge()
			if phase_time >= _windup_time:
				_begin_action()
		Phase.ACTION:
			_update_action(delta)
		Phase.RECOVER:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= _recover_time:
				if phase2_pending:
					_start_roar()
				else:
					_enter(Phase.MOVE)
		Phase.ROAR:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= cfg.roar_time:
				stage = 2
				phase2_pending = false
				summon_cooldown_left = 0.0  # reinforcements arrive soon after the roar
				_enter(Phase.MOVE)


## Starts an attack's windup. Public so tests can trigger specific attacks.
func start_attack(next: Attack) -> void:
	attack = next
	last_attack = next
	attacks_started += 1
	Sfx.play(&"telegraph", 0.7)
	match next:
		Attack.CHARGE:
			charges_left = 1 if stage == 2 else 0
			_windup_time = cfg.charge_windup * tempo()
			_aim_charge()
		Attack.VOLLEY:
			volley_gaps = PackedFloat32Array([rng.randf() * TAU])
			if stage == 2:
				volley_gaps.append(volley_gaps[0] + rng.randf_range(PI * 0.5, PI * 1.5))
			rings_fired = 0
			_windup_time = cfg.volley_windup * tempo()
		Attack.SLAM:
			slam_points = _pick_slam_points()
			_windup_time = cfg.slam_delay * tempo()
		Attack.SUMMON:
			summon_points = PackedVector2Array()
			for i in _summon_list().size():
				summon_points.append(enemy.context.pick_spawn_position())
			_windup_time = cfg.summon_windup * tempo()
	_enter(Phase.WINDUP)


func _choose_attack() -> Attack:
	var options: Array[int] = []
	var weights: Array[float] = []
	for candidate: int in [Attack.CHARGE, Attack.VOLLEY, Attack.SLAM, Attack.SUMMON]:
		if candidate == last_attack:
			continue
		if candidate == Attack.SUMMON and (summon_cooldown_left > 0.0 or count_adds() >= cfg.max_adds or _summon_list().is_empty()):
			continue
		options.append(candidate)
		weights.append(cfg.attack_weights[candidate] if candidate < cfg.attack_weights.size() else 1.0)
	var total := 0.0
	for w in weights:
		total += w
	var roll := rng.randf() * total
	for i in options.size():
		roll -= weights[i]
		if roll <= 0.0:
			return options[i] as Attack
	return options[options.size() - 1] as Attack


func _begin_action() -> void:
	match attack:
		Attack.CHARGE:
			_charge_from = enemy.global_position
			charge_hit_wall = false
			enemy.set_charging(true)
			Sfx.play(&"boss_charge")
			_enter(Phase.ACTION)
		Attack.VOLLEY:
			_fire_ring(0)
			rings_fired = 1
			if rings_fired >= volley_gaps.size():
				_finish_attack(cfg.volley_recovery)
			else:
				_enter(Phase.ACTION)
		Attack.SLAM:
			_detonate_slams()
			_finish_attack(cfg.slam_recovery)
		Attack.SUMMON:
			Sfx.play(&"boss_summon")
			_summon()
			summon_cooldown_left = cfg.summon_cooldown.y if stage == 2 else cfg.summon_cooldown.x
			_finish_attack(cfg.summon_recovery)


func _update_action(delta: float) -> void:
	match attack:
		Attack.CHARGE:
			charge_hit_wall = enemy.move_with(charge_dir * cfg.charge_speed, delta, false)
			if charge_hit_wall or enemy.global_position.distance_to(_charge_from) >= cfg.charge_distance:
				enemy.set_charging(false)
				if charges_left > 0 and not charge_hit_wall:
					charges_left -= 1
					_windup_time = cfg.charge_rewindup * tempo()
					_aim_charge()
					_enter(Phase.WINDUP)
				else:
					_finish_attack(cfg.charge_wall_stun if charge_hit_wall else cfg.charge_recovery)
		Attack.VOLLEY:
			enemy.move_with(Vector2.ZERO, delta)
			if phase_time >= cfg.volley_second_delay * rings_fired:
				_fire_ring(rings_fired)
				rings_fired += 1
			if rings_fired >= volley_gaps.size():
				_finish_attack(cfg.volley_recovery)
		_:
			enemy.move_with(Vector2.ZERO, delta)


func _finish_attack(recovery: float) -> void:
	_recover_time = recovery * tempo()
	_enter(Phase.RECOVER)


func _start_roar() -> void:
	_enter(Phase.ROAR)
	Sfx.play(&"boss_roar")
	Fx.ring(enemy.context.effects_layer, enemy.global_position, DANGER, enemy.get_body_radius(), 260.0, 0.6, 6.0)
	if is_instance_valid(enemy.target):
		enemy.target.camera.shake(0.5)


func _enter(new_phase: Phase) -> void:
	phase = new_phase
	phase_time = 0.0


func _aim_charge() -> void:
	if is_instance_valid(enemy.target):
		var to_target := enemy.target.global_position - enemy.global_position
		if to_target != Vector2.ZERO:
			charge_dir = to_target.normalized()
			enemy.face(charge_dir)


func is_charge_locked() -> bool:
	return phase == Phase.WINDUP and attack == Attack.CHARGE and phase_time >= _windup_time - cfg.charge_lock_time


## Projectile directions for volley ring `ring`: evenly spaced, minus `volley_gap`
## consecutive ones centred on the gap angle (the safe lane).
func volley_angles(ring: int) -> PackedFloat32Array:
	var angles := PackedFloat32Array()
	var n := cfg.volley_count
	var step := TAU / n
	var skip_each_side := cfg.volley_gap / 2
	for k in n:
		if k < skip_each_side or k >= n - (cfg.volley_gap - skip_each_side):
			continue
		angles.append(volley_gaps[ring] + step * (k + 0.5))
	return angles


func _fire_ring(ring: int) -> void:
	Sfx.play(&"boss_volley")
	var origin := enemy.global_position
	for angle in volley_angles(ring):
		var dir := Vector2.from_angle(angle)
		enemy.context.fire_projectile(origin + dir * (enemy.get_body_radius() + 6.0), dir, cfg.volley_speed, cfg.volley_damage, cfg.volley_range, cfg.volley_radius, &"orb")


## Slam zones: the first on the player, the rest around them but never inside one
## escape lane (random direction), so there is always a way out.
func _pick_slam_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	var center := enemy.target.global_position if is_instance_valid(enemy.target) else enemy.global_position
	var area := enemy.context.play_rect.grow(-cfg.slam_radius * 0.4)
	points.append(center)
	var escape := rng.randf() * TAU
	var lane := deg_to_rad(SLAM_ESCAPE_HALF_ANGLE)
	var count := cfg.slam_count.y if stage == 2 else cfg.slam_count.x
	for i in count - 1:
		var angle := escape + rng.randf_range(lane, TAU - lane)
		var p := center + Vector2.from_angle(angle) * rng.randf_range(cfg.slam_radius * 1.1, cfg.slam_spread)
		points.append(p.clamp(area.position, area.end))
	return points


func _detonate_slams() -> void:
	Sfx.play(&"boss_slam")
	var target := enemy.target
	for p in slam_points:
		Fx.ring(enemy.context.effects_layer, p, DANGER, cfg.slam_radius * 0.4, cfg.slam_radius, 0.3, 5.0, true)
	if is_instance_valid(target):
		target.camera.shake(0.35)
		for p in slam_points:
			if target.global_position.distance_to(p) <= cfg.slam_radius + Player.BODY_RADIUS * 0.5:
				target.take_damage(cfg.slam_damage)
				break


func _summon_list() -> Array[EnemyData]:
	return cfg.summon_phase2 if stage == 2 else cfg.summon_phase1


func _summon() -> void:
	var kinds := _summon_list()
	var room := cfg.max_adds - count_adds()
	for i in mini(mini(kinds.size(), summon_points.size()), room):
		enemy.context.summon(kinds[i], summon_points[i])


## Living enemies other than the king.
func count_adds() -> int:
	return maxi(enemy.get_tree().get_nodes_in_group(&"enemies").size() - 1, 0)


func is_vulnerable() -> bool:
	return phase == Phase.RECOVER


func contact_damage() -> float:
	match phase:
		Phase.ACTION:
			return cfg.charge_damage if attack == Attack.CHARGE else enemy.data.contact_damage
		Phase.RECOVER, Phase.ROAR, Phase.INTRO:
			return 0.0
	return enemy.data.contact_damage


func knockback_scale() -> float:
	return 0.0


func is_telegraphing() -> bool:
	return phase != Phase.MOVE


func draw_telegraph(canvas: CanvasItem) -> void:
	var pos := enemy.global_position
	var r := enemy.get_body_radius()
	match phase:
		Phase.INTRO, Phase.ROAR:
			var k := fmod(phase_time * 2.0, 1.0)
			canvas.draw_arc(pos, r + 10.0 + 60.0 * k, 0.0, TAU, 48, Color(ROYAL if phase == Phase.INTRO else DANGER, 0.8 * (1.0 - k)), 4.0)
		Phase.WINDUP:
			var progress := clampf(phase_time / maxf(_windup_time, 0.001), 0.0, 1.0)
			match attack:
				Attack.CHARGE:
					draw_lane(canvas, pos, charge_dir, cfg.charge_distance, r + 12.0, progress, is_charge_locked())
				Attack.VOLLEY:
					_draw_volley_warning(canvas, 0, progress)
				Attack.SLAM:
					for p in slam_points:
						canvas.draw_circle(p, cfg.slam_radius * progress, Color(DANGER, 0.22))
						canvas.draw_arc(p, cfg.slam_radius, 0.0, TAU, 40, Color(DANGER, 0.85), 3.0)
				Attack.SUMMON:
					for p in summon_points:
						canvas.draw_arc(p, 16.0 + 6.0 * progress, 0.0, TAU, 20, Color(ROYAL, 0.9), 3.0)
					canvas.draw_arc(pos, r + 14.0, 0.0, TAU * progress, 40, Color(ROYAL, 0.9), 4.0)
		Phase.ACTION:
			if attack == Attack.VOLLEY and rings_fired < volley_gaps.size():
				_draw_volley_warning(canvas, rings_fired, clampf(phase_time / cfg.volley_second_delay, 0.0, 1.0))
		Phase.RECOVER:
			# Gold pulse + stars: the punish window.
			var pulse := 0.5 + 0.5 * sin(phase_time * 10.0)
			canvas.draw_arc(pos, r + 8.0, 0.0, TAU, 48, Color(DAZED, 0.4 + 0.4 * pulse), 4.0)
			var top := pos + Vector2(0, -r - 14.0)
			for i in 3:
				var angle := phase_time * 6.0 + TAU * i / 3.0
				canvas.draw_circle(top + Vector2(cos(angle) * 18.0, sin(angle) * 6.0), 4.0, DAZED)


func _draw_volley_warning(canvas: CanvasItem, ring: int, progress: float) -> void:
	var pos := enemy.global_position
	var inner := enemy.get_body_radius() + 8.0
	for angle in volley_angles(ring):
		var dir := Vector2.from_angle(angle)
		canvas.draw_line(pos + dir * inner, pos + dir * (inner + 30.0 + 70.0 * progress), Color(DANGER, 0.35 + 0.5 * progress), 3.0)
	var half := (TAU / cfg.volley_count) * cfg.volley_gap * 0.5
	canvas.draw_arc(pos, inner + 60.0, volley_gaps[ring] - half, volley_gaps[ring] + half, 16, Color(SAFE, 0.85), 6.0)


func get_danger_zones() -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	match phase:
		Phase.WINDUP:
			if attack == Attack.CHARGE:
				var from := enemy.global_position
				zones.append(segment_zone(from, from + charge_dir * cfg.charge_distance, enemy.get_body_radius() + 12.0))
			elif attack == Attack.SLAM:
				for p in slam_points:
					zones.append(circle_zone(p, cfg.slam_radius))
		Phase.ACTION:
			if attack == Attack.CHARGE:
				zones.append(segment_zone(enemy.global_position, _charge_from + charge_dir * cfg.charge_distance, enemy.get_body_radius() + 12.0))
	return zones


func state_name() -> String:
	var phase_name: String = ["intro", "move", "windup", "action", "recover", "roar"][phase]
	if phase in [Phase.WINDUP, Phase.ACTION, Phase.RECOVER]:
		return "%s:%s" % [phase_name, ["charge", "volley", "slam", "summon"][attack]]
	return phase_name
