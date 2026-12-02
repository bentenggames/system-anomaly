class_name Encounter
extends Node2D
## One combat room. Regular rooms: survive until the timer runs out. Boss rooms
## (data.boss set): kill the boss; no time limit and no timed spawns (the boss
## summons its own adds). Owns the arena, entities, spawning, score and the single
## win/lose result, which resolves exactly once (guarded by `result`).

signal enemy_spawned(enemy: Enemy)
signal boss_spawned(boss: Enemy)
signal kills_changed(kills: int)
signal xp_changed(xp: int)
signal finished(result: Result)

enum Result { NONE, VICTORY, DEFEAT }

const DAMAGE_COLORS := {
	&"burn": Color("ffa040"), &"poison": Color("9be35a"), &"chain": Color("9fe8ff"),
	&"explosion": Color("ffd54a"), &"shockwave": Color("59d0ff"),
}
const VULNERABLE_COLOR := Color("ffd54a")
const EXPLOSION_COLOR := Color("ffb84a")
const EXPLOSION_KNOCKBACK := 120.0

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
@onready var enemy_projectiles_layer: Node2D = $World/EnemyProjectiles
@onready var effects_layer: Node2D = $World/Effects

## Expedition state (upgrades, carried health). Set before adding to the tree; optional.
var run_state: RunState
## Seed for spawns, enemy variation and boss pattern rolls. 0 = data.random_seed,
## or a random seed if that is 0 too. GameFlow passes the map node's seed, so the
## same expedition seed replays the same fights.
var seed_override: int = 0
var player: Player
var boss: Enemy
var spawner: EnemySpawner
var context: CombatContext
var elapsed: float = 0.0
var kills: int = 0
var xp: int = 0
var result: Result = Result.NONE
## Enemies spawned and not yet dead (includes ones still showing their telegraph).
var alive_enemies: int = 0
var _alive_by_id: Dictionary[StringName, int] = {}
var _spawn_counter: int = 0
var _fx_rng := RandomNumberGenerator.new()


func _ready() -> void:
	var run_seed := seed_override if seed_override != 0 else (data.random_seed if data.random_seed != 0 else randi())
	spawner = EnemySpawner.new(data, run_seed)
	_fx_rng.seed = run_seed + 1
	arena.build(data.arena_size)

	player = player_scene.instantiate() as Player
	if player_data_override != null:
		player.data = player_data_override
	NodeUtils.add_at(actors_layer, player, arena.size * data.player_start)
	player.attach_to_world(projectiles_layer, effects_layer)
	if run_state != null:
		player.apply_run_state(run_state)
	player.camera.set_limits_rect(arena.get_outer_rect())
	player.camera.reset_smoothing()
	player.died.connect(_on_player_died)

	context = CombatContext.new()
	context.player = player
	context.enemy_projectile_layer = enemy_projectiles_layer
	context.effects_layer = effects_layer
	context.play_rect = arena.get_play_rect()
	context.seed = run_seed
	context.summon_handler = spawn_enemy
	context.spawn_point_handler = func() -> Vector2: return spawner.pick_spawn_position(arena.get_play_rect(), player.global_position)

	if data.boss != null:
		boss = spawn_enemy(data.boss, arena.size * data.boss_start)
		boss_spawned.emit(boss)


func is_boss_room() -> bool:
	return data.boss != null


func _physics_process(delta: float) -> void:
	if result != Result.NONE:
		return
	elapsed = elapsed + delta if is_boss_room() else minf(elapsed + delta, data.duration)
	var count := spawner.update(delta, elapsed, alive_enemies)
	for i in count:
		var enemy_data := spawner.pick_enemy_type(elapsed, _alive_by_id)
		if enemy_data != null:
			spawn_enemy(enemy_data, spawner.pick_spawn_position(arena.get_play_rect(), player.global_position))
	if not is_boss_room() and elapsed >= data.duration:
		_finish(Result.VICTORY)


## Spawns an enemy (with its spawn telegraph). Also used for boss summons.
func spawn_enemy(enemy_data: EnemyData, at: Vector2) -> Enemy:
	var enemy := enemy_data.scene.instantiate() as Enemy
	_spawn_counter += 1
	enemy.setup(enemy_data, player, _spawn_counter, spawner.rng.randf_range(-1.0, 1.0), context)
	NodeUtils.add_at(enemies_layer, enemy, at)
	enemy.died.connect(_on_enemy_died)
	enemy.damaged.connect(_on_enemy_damaged)
	alive_enemies += 1
	_alive_by_id[enemy_data.id] = _alive_by_id.get(enemy_data.id, 0) + 1
	enemy_spawned.emit(enemy)
	return enemy


func alive_of(enemy_id: StringName) -> int:
	return _alive_by_id.get(enemy_id, 0)


## Seconds left in a timed room (boss rooms have no limit and return 0).
func get_remaining_time() -> float:
	return 0.0 if is_boss_room() else maxf(data.duration - elapsed, 0.0)


func is_running() -> bool:
	return result == Result.NONE


func _on_enemy_died(enemy: Enemy) -> void:
	alive_enemies -= 1
	_alive_by_id[enemy.data.id] = _alive_by_id.get(enemy.data.id, 1) - 1
	Sfx.play(&"enemy_death", 0.8 if enemy.data.body_radius > 18.0 else 1.0)
	Fx.ring(effects_layer, enemy.global_position, enemy.data.body_color, 6.0, enemy.get_body_radius() * 2.0, 0.3, 3.0)
	if result != Result.NONE:
		return
	kills += 1
	kills_changed.emit(kills)
	_drop_xp(enemy.global_position, enemy.data.xp_value)
	var heal := player.stats.get_value(StatSheet.HEAL_ON_KILL)
	if heal > 0.0:
		player.heal_from_kill(heal)
	# Volatile Bolts: kills explode, but explosion kills do not chain into more explosions.
	var boom := player.stats.get_value(StatSheet.KILL_EXPLOSION_DAMAGE)
	if boom > 0.0 and enemy.last_damage_source != &"explosion":
		explode(enemy.global_position, boom)
	if enemy == boss:
		_finish(Result.VICTORY)


## Kill explosion from the Volatile Bolts upgrade.
func explode(at: Vector2, damage: float) -> void:
	var radius := player.weapon_data.kill_explosion_radius
	Fx.ring(effects_layer, at, EXPLOSION_COLOR, radius * 0.3, radius, 0.3, 3.0, true)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as Enemy
		if enemy == null or not enemy.is_damageable():
			continue
		var offset := enemy.global_position - at
		if offset.length() <= radius + enemy.get_body_radius():
			var push := offset.normalized() if offset != Vector2.ZERO else Vector2.RIGHT
			enemy.take_hit(damage, push * EXPLOSION_KNOCKBACK, &"explosion")


func _on_enemy_damaged(enemy: Enemy, amount: float, source: StringName) -> void:
	if amount <= 0.0:
		return
	var at := enemy.global_position + Vector2(_fx_rng.randf_range(-6.0, 6.0), -enemy.get_body_radius() - 8.0)
	var color: Color = DAMAGE_COLORS.get(source, Color.WHITE)
	if enemy.is_vulnerable():
		color = VULNERABLE_COLOR
	var dot := source == &"burn" or source == &"poison"
	Fx.text(effects_layer, at, str(maxi(roundi(amount), 1)), color, 12 if dot else 14)
	if not dot:
		Sfx.play(&"hit")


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
		# Winning vacuums up every XP orb still on the floor.
		for node in pickups_layer.get_children():
			var orb := node as XpOrb
			if orb != null:
				orb.collect()
	finished.emit(new_result)
