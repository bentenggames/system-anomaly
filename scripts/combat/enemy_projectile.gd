class_name EnemyProjectile
extends Area2D
## Slow enemy projectile (arrow, boss orb). Hurts the player on touch unless the
## player is invulnerable (dash i-frames pass straight through). Stops on walls.
## Arcane Burst destroys these.

var direction: Vector2 = Vector2.RIGHT
var speed: float = 250.0
var damage: float = 8.0
var radius: float = 5.0
var kind: StringName = &"arrow"
var _life: float = 2.0
var _spent: bool = false


func setup(p_direction: Vector2, p_speed: float, p_damage: float, max_range: float, p_radius: float, p_kind: StringName) -> void:
	direction = p_direction.normalized()
	speed = p_speed
	damage = p_damage
	radius = p_radius
	kind = p_kind
	_life = max_range / maxf(speed, 1.0)


func _ready() -> void:
	add_to_group(&"enemy_projectiles")
	var shape := CircleShape2D.new()
	shape.radius = radius
	$CollisionShape2D.shape = shape
	rotation = direction.angle()
	$Sprite.texture = PlaceholderArt.enemy_projectile(kind, radius)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _spent:
		return
	position += direction * speed * delta
	_life -= delta
	if _life <= 0.0:
		_expire()
		return
	# Checked every step (not only on entry) so a projectile still overlapping the
	# player when dash invulnerability ends can hit.
	for body in get_overlapping_bodies():
		var player := body as Player
		if player != null and player.take_damage(damage) > 0.0:
			_expire()
			return


func _on_body_entered(body: Node2D) -> void:
	if not _spent and body is StaticBody2D:
		_expire()


## Removes the projectile with a small puff (used by Arcane Burst).
func destroy(effects_parent: Node) -> void:
	if _spent:
		return
	Fx.ring(effects_parent, global_position, Color("ffd9a0"), 2.0, 12.0, 0.2, 2.0)
	_expire()


func is_spent() -> bool:
	return _spent


func _expire() -> void:
	_spent = true
	remove_from_group(&"enemy_projectiles")
	set_deferred("monitoring", false)
	queue_free()
