class_name CombatContext
extends RefCounted
## What enemies may use from their encounter: the player, node layers to spawn into,
## an on-screen check, and summoning. Keeps enemy code independent of Encounter.

## Enemies only start attacks this far inside the visible area, so telegraphs are
## never hidden at the screen edge or under the HUD.
const ATTACK_MARGIN := 60.0

var player: Player
var enemy_projectile_layer: Node
var effects_layer: Node
var play_rect: Rect2 = Rect2(-5000, -5000, 10000, 10000)
## The area guaranteed to be visible (the base viewport; "expand" only shows more).
var view_size: Vector2 = Vector2(
	ProjectSettings.get_setting("display/window/size/viewport_width", 1280),
	ProjectSettings.get_setting("display/window/size/viewport_height", 720))
var seed: int = 1
var enemy_projectile_scene: PackedScene = preload("res://scenes/projectiles/enemy_projectile.tscn")
## func(enemy_data: EnemyData, position: Vector2) -> Enemy. Set by the encounter.
var summon_handler: Callable
## func() -> Vector2: a safe spawn point (far enough from the player).
var spawn_point_handler: Callable


## Where the camera is centred: the player, clamped by the arena camera limits.
func camera_center() -> Vector2:
	if not is_instance_valid(player):
		return play_rect.get_center()
	var outer := play_rect.grow(Arena.WALL_THICKNESS)
	var half := view_size * 0.5
	var c := player.global_position
	c.x = clampf(c.x, outer.position.x + half.x, outer.end.x - half.x) if outer.size.x > view_size.x else outer.get_center().x
	c.y = clampf(c.y, outer.position.y + half.y, outer.end.y - half.y) if outer.size.y > view_size.y else outer.get_center().y
	return c


## Enemies only start attacks from inside the visible area (no offscreen attacks).
func is_on_screen(point: Vector2, margin: float = 24.0) -> bool:
	var center := camera_center()
	var half := view_size * 0.5 - Vector2(margin, margin)
	return absf(point.x - center.x) <= half.x and absf(point.y - center.y) <= half.y


func fire_projectile(origin: Vector2, direction: Vector2, speed: float, damage: float, max_range: float, radius: float, kind: StringName) -> EnemyProjectile:
	if enemy_projectile_layer == null:
		return null
	var projectile := enemy_projectile_scene.instantiate() as EnemyProjectile
	projectile.setup(direction, speed, damage, max_range, radius, kind)
	NodeUtils.add_at(enemy_projectile_layer, projectile, origin)
	return projectile


func summon(enemy_data: EnemyData, position: Vector2) -> Enemy:
	if summon_handler.is_valid():
		return summon_handler.call(enemy_data, position)
	return null


func pick_spawn_position() -> Vector2:
	if spawn_point_handler.is_valid():
		return spawn_point_handler.call()
	return play_rect.get_center()
