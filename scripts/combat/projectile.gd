class_name Projectile
extends Area2D
## Straight-flying player projectile. Hits each enemy at most once, stops on walls.

var direction: Vector2 = Vector2.RIGHT
var speed: float = 500.0
var damage: float = 10.0
var knockback: float = 0.0
var pierce_left: int = 0
var radius: float = 5.0
var color: Color = Color.WHITE
var _life: float = 1.0
var _spent: bool = false
var _hit_ids: Dictionary[int, bool] = {}
## Weapon that fired this bolt; resolves on-hit upgrade effects. May be null.
var _source: AutoWeapon


func setup(p_direction: Vector2, p_damage: float, weapon: WeaponData, source: AutoWeapon = null, p_pierce: int = -1, p_knockback: float = -1.0) -> void:
	direction = p_direction.normalized()
	damage = p_damage
	speed = weapon.projectile_speed
	knockback = p_knockback if p_knockback >= 0.0 else weapon.knockback
	pierce_left = p_pierce if p_pierce >= 0 else weapon.pierce
	radius = weapon.projectile_radius
	color = weapon.projectile_color
	_source = source
	# Fly a little past the targeting range, then expire.
	_life = weapon.attack_range * 1.25 / maxf(speed, 1.0)


func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = radius
	$CollisionShape2D.shape = shape
	rotation = direction.angle()
	$Sprite.texture = PlaceholderArt.bolt(color, radius)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _spent:
		return
	position += direction * speed * delta
	_life -= delta
	if _life <= 0.0:
		_expire()


func _on_body_entered(body: Node2D) -> void:
	if _spent:
		return
	var enemy := body as Enemy
	if enemy == null:
		_expire()  # hit a wall
		return
	var id := enemy.get_instance_id()
	if _hit_ids.has(id) or not enemy.is_damageable():
		return  # already hit, or dying: fly through
	_hit_ids[id] = true
	if is_instance_valid(_source):
		_source.apply_hit(enemy, damage, direction, knockback)
	else:
		enemy.take_hit(damage, direction * knockback, &"bolt")
	if pierce_left <= 0:
		_expire()
	else:
		pierce_left -= 1


func is_spent() -> bool:
	return _spent


func _expire() -> void:
	_spent = true
	set_deferred("monitoring", false)
	queue_free()
