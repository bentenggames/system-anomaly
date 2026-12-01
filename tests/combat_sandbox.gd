class_name CombatSandbox
extends Node2D
## Minimal world for integration tests: a player at the origin plus node layers and a
## CombatContext (so archers can shoot), without arena walls or the spawner.

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const CHASER_DATA := "res://data/enemies/chaser.tres"
const ARCHER_DATA := "res://data/enemies/archer.tres"
const BRUTE_DATA := "res://data/enemies/brute.tres"

var player: Player
var enemies: Node2D
var projectiles: Node2D
var effects: Node2D
var enemy_projectiles: Node2D
var context: CombatContext
var _spawn_counter: int = 0


## Builds the sandbox under the suite's scene root (freed automatically after the test).
static func create(suite: TestSuite, player_data: PlayerData = null) -> CombatSandbox:
	var box := CombatSandbox.new()
	suite.add_node(box)
	box.enemies = Node2D.new()
	box.projectiles = Node2D.new()
	box.effects = Node2D.new()
	box.enemy_projectiles = Node2D.new()
	box.add_child(box.enemies)
	box.add_child(box.projectiles)
	box.add_child(box.enemy_projectiles)
	box.add_child(box.effects)
	box.player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	if player_data != null:
		box.player.data = player_data
	box.add_child(box.player)
	box.player.attach_to_world(box.projectiles, box.effects)
	box.context = CombatContext.new()
	box.context.player = box.player
	box.context.enemy_projectile_layer = box.enemy_projectiles
	box.context.effects_layer = box.effects
	return box


static func chaser_data() -> EnemyData:
	return (load(CHASER_DATA) as EnemyData).duplicate()


static func archer_data() -> EnemyData:
	return (load(ARCHER_DATA) as EnemyData).duplicate()


static func brute_data() -> EnemyData:
	return (load(BRUTE_DATA) as EnemyData).duplicate()


## Adds a wall (StaticBody2D on the world layer) covering `rect`.
func add_wall(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Arena.WORLD_LAYER
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	NodeUtils.add_at(self, body, rect.get_center())


## Spawns an enemy. follow = false keeps it stationary (no target).
func spawn_enemy(at: Vector2, active: bool = true, follow: bool = false, enemy_data: EnemyData = null) -> Enemy:
	var data := enemy_data if enemy_data != null else chaser_data()
	var enemy := data.scene.instantiate() as Enemy
	_spawn_counter += 1
	enemy.setup(data, player if follow else null, _spawn_counter, 0.0, context)
	NodeUtils.add_at(enemies, enemy, at)
	if active:
		enemy.activate_now()
	return enemy
