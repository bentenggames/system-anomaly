class_name CombatSandbox
extends Node2D
## Minimal world for integration tests: a player at the origin plus node layers,
## without arena walls or the spawner.

const PLAYER_SCENE := "res://scenes/player/player.tscn"
const CHASER_DATA := "res://data/enemies/chaser.tres"

var player: Player
var enemies: Node2D
var projectiles: Node2D
var effects: Node2D
var _spawn_counter: int = 0


## Builds the sandbox under the suite's scene root (freed automatically after the test).
static func create(suite: TestSuite, player_data: PlayerData = null) -> CombatSandbox:
	var box := CombatSandbox.new()
	suite.add_node(box)
	box.enemies = Node2D.new()
	box.projectiles = Node2D.new()
	box.effects = Node2D.new()
	box.add_child(box.enemies)
	box.add_child(box.projectiles)
	box.add_child(box.effects)
	box.player = (load(PLAYER_SCENE) as PackedScene).instantiate() as Player
	if player_data != null:
		box.player.data = player_data
	box.add_child(box.player)
	box.player.attach_to_world(box.projectiles, box.effects)
	return box


static func chaser_data() -> EnemyData:
	return (load(CHASER_DATA) as EnemyData).duplicate()


## Spawns an enemy. follow = false keeps it stationary (no target).
func spawn_enemy(at: Vector2, active: bool = true, follow: bool = false, enemy_data: EnemyData = null) -> Enemy:
	var data := enemy_data if enemy_data != null else chaser_data()
	var enemy := data.scene.instantiate() as Enemy
	_spawn_counter += 1
	enemy.setup(data, player if follow else null, _spawn_counter)
	NodeUtils.add_at(enemies, enemy, at)
	if active:
		enemy.activate_now()
	return enemy
