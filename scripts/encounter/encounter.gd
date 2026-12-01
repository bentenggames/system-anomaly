class_name Encounter
extends Node2D
## One timed survival fight. Owns the arena, entities, spawning, score and the single
## win/lose result. Survive until the timer expires to win; reach 0 HP to lose.
## The result resolves exactly once (guarded by `result`).

signal enemy_spawned(enemy: Enemy)
signal kills_changed(kills: int)
signal xp_changed(xp: int)
signal finished(result: Result)

enum Result { NONE, VICTORY, DEFEAT }

@export var data: EncounterData
@export var player_scene: PackedScene
@export var xp_orb_scene: PackedScene
## Optional override (tests, future loadouts). Null keeps the player scene's data.
@export var player_data_override: PlayerData

@onready var arena: Arena = $Arena
@onready var pickups_layer: Node2D = $World/Pickups
@onready var enemies_layer: Node2D = $World/Enemies
@onready var actors_layer: Node2D = $World/Actors
@onready var projectiles_layer: Node2D = $World/Projectiles
@onready var effects_layer: Node2D = $World/Effects

var player: Player
var spawner: EnemySpawner
var elapsed: float = 0.0
var kills: int = 0
var xp: int = 0
var result: Result = Result.NONE
## Enemies spawned and not yet dead (includes ones still showing their telegraph).
var alive_enemies: int = 0
var _spawn_counter: int = 0
var _fx_rng := RandomNumberGenerator.new()


func _ready() -> void:
	var run_seed := data.random_seed if data.random_seed != 0 else randi()
	spawner = EnemySpawner.new(data, run_seed)
	_fx_rng.seed = run_seed + 1
	arena.build(data.arena_size, run_seed)

	player = player_scene.instantiate() as Player
	if player_data_override != null:
		player.data = player_data_override
	NodeUtils.add_at(actors_layer, player, arena.get_center())
	player.attach_to_world(projectiles_layer, effects_layer)
	player.camera.set_limits_rect(arena.get_outer_rect())
	player.camera.reset_smoothing()
	player.died.connect(_on_player_died)


func _physics_process(delta: float) -> void:
	if result != Result.NONE:
		return
	elapsed = minf(elapsed + delta, data.duration)
	var count := spawner.update(delta, elapsed, alive_enemies)
	for i in count:
		var enemy_data := spawner.pick_enemy_type()
		if enemy_data != null:
			spawn_enemy(enemy_data, spawner.pick_spawn_position(arena.get_play_rect(), player.global_position))
	if elapsed >= data.duration:
		_finish(Result.VICTORY)


func spawn_enemy(enemy_data: EnemyData, at: Vector2) -> Enemy:
	var enemy := enemy_data.scene.instantiate() as Enemy
	_spawn_counter += 1
	enemy.setup(enemy_data, player, _spawn_counter, spawner.rng.randf_range(-1.0, 1.0))
	NodeUtils.add_at(enemies_layer, enemy, at)
	enemy.died.connect(_on_enemy_died)
	enemy.damaged.connect(_on_enemy_damaged)
	alive_enemies += 1
	enemy_spawned.emit(enemy)
	return enemy


func get_remaining_time() -> float:
	return maxf(data.duration - elapsed, 0.0)


func is_running() -> bool:
	return result == Result.NONE


func _on_enemy_died(enemy: Enemy) -> void:
	alive_enemies -= 1
	Fx.ring(effects_layer, enemy.global_position, enemy.data.body_color, 6.0, 28.0, 0.3, 3.0)
	if result != Result.NONE:
		return
	kills += 1
	kills_changed.emit(kills)
	_drop_xp(enemy.global_position, enemy.data.xp_value)


func _on_enemy_damaged(enemy: Enemy, amount: float) -> void:
	if amount <= 0.0:
		return
	var at := enemy.global_position + Vector2(_fx_rng.randf_range(-6.0, 6.0), -enemy.get_body_radius() - 8.0)
	Fx.text(effects_layer, at, str(roundi(amount)))


func _drop_xp(at: Vector2, value: int) -> void:
	if value <= 0 or xp_orb_scene == null:
		return
	var orb := xp_orb_scene.instantiate() as XpOrb
	orb.setup(value, player, Vector2.from_angle(_fx_rng.randf() * TAU) * 70.0)
	NodeUtils.add_at(pickups_layer, orb, at)
	orb.collected.connect(_on_orb_collected)


func _on_orb_collected(_orb: XpOrb, value: int) -> void:
	if result == Result.DEFEAT:
		return
	xp += value
	xp_changed.emit(xp)


func _on_player_died() -> void:
	_finish(Result.DEFEAT)


func _finish(new_result: Result) -> void:
	if result != Result.NONE:
		return  # already resolved; never emit twice
	result = new_result
	player.input_enabled = false
	if new_result == Result.VICTORY:
		# Surviving vacuums up every XP orb still on the floor.
		for node in pickups_layer.get_children():
			var orb := node as XpOrb
			if orb != null:
				orb.collect()
	finished.emit(new_result)
