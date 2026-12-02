class_name AutoWeapon
extends Node2D
## Automatic weapon: fires at the nearest targetable enemy within range.
## Upgrade mechanics read from the player's StatSheet: projectile count (extra targets),
## pierce, knockback, burn, poison and chain lightning on hit.

signal fired(direction: Vector2)

const CHAIN_COLOR := Color("9fe8ff")

## Projectiles spawn this far from the player's centre.
const SPAWN_OFFSET := 14.0

var data: WeaponData
var projectile_parent: Node
var _player: Player
## Time accumulated toward the next shot. Kept between shots so the average
## fire rate is exact regardless of physics tick rate.
var _charge: float = 0.0


func setup(player: Player, weapon: WeaponData) -> void:
	_player = player
	data = weapon
	_charge = get_attack_interval()  # first shot is ready immediately


func get_attack_interval() -> float:
	return data.base_attack_interval / _player.stats.get_value(StatSheet.ATTACK_SPEED)


func get_damage() -> float:
	return _player.stats.get_value(StatSheet.AUTO_DAMAGE)


func _physics_process(delta: float) -> void:
	if data == null or projectile_parent == null or not _player.can_attack():
		return
	var interval := get_attack_interval()
	_charge += delta
	if _charge < interval:
		return
	var target := Targeting.find_nearest_enemy(global_position, get_tree().get_nodes_in_group(&"enemies"), data.attack_range)
	if target == null:
		_charge = interval  # stay ready and fire the moment something enters range
		return
	_charge = minf(_charge - interval, interval)
	fire_at(target)


func fire_at(target: Enemy) -> void:
	var origin := global_position
	var aim := predict_aim_point(origin, target.global_position, target.velocity, data.projectile_speed)
	var direction := origin.direction_to(aim)
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	var stats := _player.stats
	var count := stats.get_int(StatSheet.PROJECTILE_COUNT)
	# Split Bolt: extra bolts go to the next-nearest enemies; when there are fewer
	# targets than bolts, the spare bolts converge on the main target with a slight
	# alternating offset so they still hit large enemies.
	var targets: Array[Enemy] = [target]
	if count > 1:
		for other in Targeting.nearest_enemies(origin, get_tree().get_nodes_in_group(&"enemies"), data.attack_range, count):
			if other != target and targets.size() < count:
				targets.append(other)
	var spread := deg_to_rad(data.spread_degrees)
	for i in count:
		var bolt_dir := direction
		if i < targets.size() and i > 0:
			var other_aim := predict_aim_point(origin, targets[i].global_position, targets[i].velocity, data.projectile_speed)
			bolt_dir = origin.direction_to(other_aim)
		elif i >= targets.size():
			var k := i - targets.size() + 1
			bolt_dir = direction.rotated(spread * ceili(k / 2.0) * (1.0 if k % 2 == 1 else -1.0))
		var projectile := data.projectile_scene.instantiate() as Projectile
		projectile.setup(bolt_dir, get_damage(), data, self, stats.get_int(StatSheet.PIERCE), stats.get_value(StatSheet.KNOCKBACK))
		NodeUtils.add_at(projectile_parent, projectile, origin + bolt_dir * SPAWN_OFFSET)
	Sfx.play(&"bolt")
	fired.emit(direction)


## Resolves a bolt hit: damage, then on-hit effects from upgrades.
func apply_hit(enemy: Enemy, damage: float, direction: Vector2, knockback: float) -> void:
	enemy.take_hit(damage, direction * knockback, &"bolt")
	var stats := _player.stats
	var burn := stats.get_value(StatSheet.BURN_DPS)
	if burn > 0.0:
		enemy.status.apply_burn(burn, data.burn_duration)
	var poison := stats.get_value(StatSheet.POISON_DPS)
	if poison > 0.0:
		enemy.status.apply_poison(poison, data.poison_max_stacks, data.poison_duration)
	var chains := stats.get_int(StatSheet.CHAIN_COUNT)
	if chains > 0:
		chain_from(enemy, damage * data.chain_damage_ratio, chains)


## Chain lightning: jumps from `origin_enemy` to the nearest unhit enemy in range,
## `jumps` times, dealing `damage` each.
func chain_from(origin_enemy: Enemy, damage: float, jumps: int) -> void:
	var hit: Array[Enemy] = [origin_enemy]
	var from := origin_enemy.global_position
	for i in jumps:
		var best: Enemy = null
		var best_sq := data.chain_range * data.chain_range
		for node in get_tree().get_nodes_in_group(&"enemies"):
			var enemy := node as Enemy
			if enemy == null or not enemy.is_damageable() or enemy in hit:
				continue
			var d_sq := from.distance_squared_to(enemy.global_position)
			if d_sq <= best_sq:
				best = enemy
				best_sq = d_sq
		if best == null:
			return
		Fx.line(_player.effects_parent, from, best.global_position, CHAIN_COLOR, 3.0, 0.15)
		hit.append(best)
		from = best.global_position
		best.take_hit(damage, Vector2.ZERO, &"chain")


## One-step lead: aim where the target will be after the projectile's travel time.
static func predict_aim_point(origin: Vector2, target_position: Vector2, target_velocity: Vector2, projectile_speed: float) -> Vector2:
	var travel_time := origin.distance_to(target_position) / maxf(projectile_speed, 1.0)
	return target_position + target_velocity * travel_time
