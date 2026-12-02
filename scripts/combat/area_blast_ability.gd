class_name AreaBlastAbility
extends Node2D
## Manually triggered area blast aimed at the mouse (Arcane Burst in the prototype).
## Damage is applied instantly on cast so the ability feels responsive. It also
## destroys enemy projectiles in the blast. Cooldown comes from the player's
## ACTIVE_COOLDOWN stat (set by Player._refresh_cooldowns).

signal activated(center: Vector2, hits: int)

var data: ActiveAbilityData
var cooldown := Cooldown.new()
var effects_parent: Node
var reticle: TargetingReticle
var _player: Player


func setup(player: Player, ability: ActiveAbilityData) -> void:
	_player = player
	data = ability
	cooldown.duration = data.cooldown
	reticle = TargetingReticle.new()
	reticle.radius = data.radius
	reticle.color = data.color
	add_child(reticle)


func _physics_process(delta: float) -> void:
	cooldown.tick(delta)


func _process(_delta: float) -> void:
	if reticle == null:
		return
	reticle.visible = _player.can_attack()
	reticle.global_position = clamp_target(get_global_mouse_position())
	reticle.cooldown_ratio = cooldown.ratio_remaining()


## Limits a world point to the ability's cast range around the player.
func clamp_target(world_point: Vector2) -> Vector2:
	var origin := _player.global_position
	return origin + (world_point - origin).limit_length(data.cast_range)


## Casts at world_point (clamped to range). Returns false if on cooldown or unable to act.
func try_activate(world_point: Vector2) -> bool:
	if data == null or not cooldown.is_ready() or not _player.can_attack():
		return false
	var center := clamp_target(world_point)
	var hits := 0
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_damageable():
			continue
		var offset := enemy.global_position - center
		if offset.length() > data.radius + enemy.get_body_radius():
			continue
		var push := offset.normalized() if offset != Vector2.ZERO else Vector2.RIGHT
		enemy.take_hit(_player.stats.get_value(StatSheet.ACTIVE_DAMAGE), push * data.knockback, &"burst")
		hits += 1
	# The blast also destroys enemy projectiles inside it.
	for node in get_tree().get_nodes_in_group(&"enemy_projectiles"):
		var projectile := node as EnemyProjectile
		if projectile != null and projectile.global_position.distance_to(center) <= data.radius:
			projectile.destroy(effects_parent)
	cooldown.start()
	Sfx.play(&"burst")
	Fx.ring(effects_parent, center, data.color, data.radius * 0.3, data.radius, 0.35, 4.0, true)
	Fx.ring(effects_parent, center, Color.WHITE, 4.0, data.radius * 0.6, 0.2, 2.0)
	_player.camera.shake(0.3)
	activated.emit(center, hits)
	return true
