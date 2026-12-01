class_name AutoWeapon
extends Node2D
## Automatic weapon: fires at the nearest targetable enemy within range.

signal fired(direction: Vector2)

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
	var projectile := data.projectile_scene.instantiate() as Projectile
	projectile.setup(direction, get_damage(), data)
	NodeUtils.add_at(projectile_parent, projectile, origin + direction * SPAWN_OFFSET)
	fired.emit(direction)


## One-step lead: aim where the target will be after the projectile's travel time.
static func predict_aim_point(origin: Vector2, target_position: Vector2, target_velocity: Vector2, projectile_speed: float) -> Vector2:
	var travel_time := origin.distance_to(target_position) / maxf(projectile_speed, 1.0)
	return target_position + target_velocity * travel_time
