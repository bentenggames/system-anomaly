extends TestSuite
## Upgrade offers, stacking rules and every upgrade mechanic.

const EXPEDITION := "res://data/expeditions/goblin_caverns.tres"

var expedition: ExpeditionData


func before_each() -> void:
	expedition = load(EXPEDITION) as ExpeditionData


func _upgrade(id: StringName) -> UpgradeData:
	for upgrade in expedition.upgrade_pool:
		if upgrade.id == id:
			return upgrade
	return null


## Sandbox whose player has `stacks` applied (ignores max_stacks on purpose for cap tests).
func _box_with(stacks: Dictionary) -> CombatSandbox:
	var box := CombatSandbox.create(self)
	var run := RunState.new(expedition, 1)
	for id: StringName in stacks:
		run.stacks[id] = stacks[id]
	box.player.apply_run_state(run)
	return box


func test_offers_are_three_distinct_eligible_upgrades() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var stacks := {&"split_bolt": 2, &"arc_chain": 2, &"swift_step": 2}  # maxed
	for i in 300:
		var offer := UpgradeSystem.roll_offer(expedition.upgrade_pool, stacks, 3, expedition.rarity_weights, rng)
		check_eq(offer.size(), 3, "three choices")
		var ids := {}
		for upgrade in offer:
			check(not ids.has(upgrade.id), "no duplicates in one offer")
			ids[upgrade.id] = true
			check(int(stacks.get(upgrade.id, 0)) < upgrade.max_stacks, "maxed upgrades are never offered")
		if not failures.is_empty():
			return


func test_offers_are_deterministic_and_never_rerolled() -> void:
	var a := RunState.new(expedition, 99)
	var b := RunState.new(expedition, 99)
	a.select(a.available_nodes()[0])
	b.select(b.available_nodes()[0])
	var first := a.get_offer()
	check_eq(first, b.get_offer(), "same seed and node give the same offer")
	check_eq(first, a.get_offer(), "asking again returns the same offer (no reroll)")
	a.choose(first[0])
	check(a.pending_offer.is_empty(), "choosing consumes the offer")


func test_rarer_upgrades_are_offered_less_often() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var seen := [0, 0, 0]
	for i in 2000:
		for upgrade in UpgradeSystem.roll_offer(expedition.upgrade_pool, {}, 1, expedition.rarity_weights, rng):
			seen[upgrade.rarity] += 1
	var per_common: float = seen[0] / 5.0
	var per_rare: float = seen[2] / 4.0
	check(per_common > per_rare * 2.0, "each common appears far more often than each rare (%s)" % [seen])


func test_offers_shrink_when_almost_everything_is_maxed() -> void:
	var stacks := {}
	for upgrade in expedition.upgrade_pool:
		stacks[upgrade.id] = upgrade.max_stacks
	stacks.erase(&"vitality")
	var rng := RandomNumberGenerator.new()
	var offer := UpgradeSystem.roll_offer(expedition.upgrade_pool, stacks, 3, expedition.rarity_weights, rng)
	check_eq(offer.size(), 1, "only the remaining upgrade is offered")


func test_numeric_upgrades_stack_through_statsheet() -> void:
	var box := _box_with({&"sharpened_focus": 2, &"quickcast": 1})
	check_near(box.player.auto_weapon.get_damage(), 10.0 * 1.5, 0.001, "2 x +25% damage")
	check_near(box.player.auto_weapon.get_attack_interval(), 0.8 / 1.15, 0.001, "+15% attack speed shortens the interval")


func test_cooldown_reduction_is_capped() -> void:
	var box := _box_with({&"swift_step": 9, &"arcane_mastery": 9})
	check_near(box.player.dash_cooldown.duration, 1.5, 0.001, "dash cooldown floors at 50%")
	check_near(box.player.active_ability.cooldown.duration, 4.0, 0.001, "burst cooldown floors at 50%")
	var one := _box_with({&"arcane_mastery": 1})
	check_near(one.player.active_ability.cooldown.duration, 8.0 * 0.8, 0.001, "one stack: -20%")
	check_near(one.player.stats.get_value(StatSheet.ACTIVE_DAMAGE), 40.0 * 1.15, 0.001, "one stack: +15% Burst damage")


func test_split_bolt_fires_a_fan() -> void:
	var box := _box_with({&"split_bolt": 2})
	box.spawn_enemy(Vector2(250, 0))
	await physics_frames(2)
	var bolts := box.projectiles.get_children()
	check_eq(bolts.size(), 3, "three bolts per shot")
	if bolts.size() == 3:
		var angles: Array[float] = []
		for bolt: Projectile in bolts:
			angles.append(bolt.direction.angle())
		angles.sort()
		check(angles[0] < angles[1] and angles[1] < angles[2], "bolts fan out in different directions")


func test_split_bolt_extra_bolt_seeks_another_enemy() -> void:
	var box := _box_with({&"split_bolt": 1})
	box.spawn_enemy(Vector2(200, 0))
	box.spawn_enemy(Vector2(0, 260))
	await physics_frames(2)
	var directions: Array[Vector2] = []
	for bolt: Projectile in box.projectiles.get_children():
		directions.append(bolt.direction)
	check_eq(directions.size(), 2, "two bolts")
	var hits_right := directions.any(func(d: Vector2) -> bool: return d.dot(Vector2.RIGHT) > 0.99)
	var hits_down := directions.any(func(d: Vector2) -> bool: return d.dot(Vector2.DOWN) > 0.99)
	check(hits_right and hits_down, "one bolt per enemy: %s" % [directions])


func test_piercing_bolt_hits_two_in_a_row() -> void:
	var box := _box_with({&"piercing_bolts": 1})
	var front := box.spawn_enemy(Vector2(150, 0))
	var back := box.spawn_enemy(Vector2(200, 0))
	await simulate(0.5)
	check_near(front.health.current, 9.0, 0.01, "front enemy hit (11 damage with +10%)")
	check_near(back.health.current, 9.0, 0.01, "bolt pierced into the second enemy")


func test_chain_lightning_jumps_to_a_nearby_enemy() -> void:
	var box := _box_with({&"arc_chain": 1})
	var target := box.spawn_enemy(Vector2(150, 0))
	var neighbour := box.spawn_enemy(Vector2(150, 110))
	var far := box.spawn_enemy(Vector2(150, -400))
	await simulate(0.4)
	check_near(target.health.current, 10.0, 0.01, "bolt hit")
	check_near(neighbour.health.current, 20.0 - 8.0, 0.01, "chain dealt 80% to the neighbour")
	check_near(far.health.current, 20.0, 0.01, "chain range is limited")


func test_burn_ticks_and_refreshes() -> void:
	var status := StatusEffects.new()
	status.apply_burn(4.0, 3.0)
	var total := 0.0
	for i in 60 * 4:
		total += status.update(1.0 / 60.0).x
	check_near(total, 12.0, 2.01, "4 dps for 3 s (tick granularity +/- one tick)")
	check(not status.is_burning(), "burn expires")
	status.apply_burn(4.0, 3.0)
	for i in 60 * 2:
		status.update(1.0 / 60.0)
	status.apply_burn(4.0, 3.0)  # refresh
	check_near(status.burn_left, 3.0, 0.001, "re-applying refreshes the duration")


func test_poison_stacks_up_to_its_cap() -> void:
	var status := StatusEffects.new()
	for i in 8:
		status.apply_poison(1.5, 5, 4.0)
	check_eq(status.poison_stacks, 5, "stacks capped at 5")
	var due := 0.0
	for i in 66:  # 1.1 s: two 0.5 s ticks even with float drift
		due += status.update(1.0 / 60.0).y
	check_near(due, 5 * 1.5, 0.01, "5 stacks x 1.5 dps over two ticks (1 s)")


func test_burn_and_poison_apply_through_bolts() -> void:
	var box := _box_with({&"ignite": 1, &"venom": 1})
	var brute_data := CombatSandbox.chaser_data()
	brute_data.max_health = 500.0
	var enemy := box.spawn_enemy(Vector2(200, 0), true, false, brute_data)
	await simulate(0.5)
	check(enemy.status.is_burning(), "bolt hit ignites")
	check(enemy.status.is_poisoned(), "bolt hit poisons")
	var before := enemy.health.current
	box.player.auto_weapon.set_physics_process(false)
	await simulate(1.0)
	check(enemy.health.current < before - 4.0, "damage over time keeps hurting without new hits")


func test_shockwave_dash_damages_nearby_enemies() -> void:
	var box := _box_with({&"shockwave_dash": 1})
	box.player.auto_weapon.set_physics_process(false)
	var near := box.spawn_enemy(Vector2(50, 0))
	var far := box.spawn_enemy(Vector2(300, 0))
	box.player.request_dash()
	await physics_frames(2)
	check(not is_instance_valid(near) or near.health.is_dead(), "25 shockwave damage kills a 20 HP goblin")
	check_near(far.health.current, 20.0, 0.01, "outside the shockwave radius")


func test_burst_destroys_enemy_projectiles() -> void:
	var box := _box_with({})
	var arrow := box.context.fire_projectile(Vector2(200, 0), Vector2.LEFT, 100.0, 8.0, 600.0, 5.0, &"arrow")
	var other := box.context.fire_projectile(Vector2(0, 300), Vector2.UP, 1.0, 8.0, 600.0, 5.0, &"arrow")
	box.player.active_ability.try_activate(Vector2(200, 0))
	check(arrow.is_spent(), "arrow inside the blast destroyed")
	check(not other.is_spent(), "arrow outside the blast untouched")


func test_bloodthirst_heals_one_per_four_kills_per_stack() -> void:
	var encounter := _encounter_with({&"bloodthirst": 2})
	encounter.player.health.take_damage(30.0)
	var chaser := CombatSandbox.chaser_data()
	var healed_after: Array[float] = []
	for i in 4:
		var enemy := encounter.spawn_enemy(chaser, encounter.player.global_position + Vector2(300, 40 * i))
		enemy.activate_now()
		enemy.take_hit(999.0, Vector2.ZERO, &"bolt")
		healed_after.append(encounter.player.health.current)
	check_eq(healed_after, [70.0, 71.0, 71.0, 72.0], "2 stacks = 0.5 per kill, paid out in whole points")


func test_volatile_bolts_explode_without_chain_reactions() -> void:
	var encounter := _encounter_with({&"volatile_bolts": 1})
	var weak := CombatSandbox.chaser_data()
	weak.max_health = 10.0
	var tough := CombatSandbox.chaser_data()
	tough.max_health = 100.0
	var origin := encounter.player.global_position + Vector2(400, 0)
	var first := encounter.spawn_enemy(weak, origin)
	var second := encounter.spawn_enemy(weak, origin + Vector2(50, 0))  # inside the first blast
	var third := encounter.spawn_enemy(tough, origin + Vector2(100, 0))  # only inside the second
	for enemy in [first, second, third]:
		enemy.activate_now()
	first.take_hit(999.0, Vector2.ZERO, &"bolt")
	check(second.health.is_dead(), "kill explosion killed the neighbour (14 >= 10)")
	check_near(third.health.current, 100.0, 0.01, "explosion kills do not explode again")


func test_vitality_raises_max_and_heals_next_room() -> void:
	var run := RunState.new(expedition, 3)
	run.health = 50.0
	run.choose(_upgrade(&"vitality"))
	var box := CombatSandbox.create(self)
	box.player.apply_run_state(run)
	check_near(box.player.health.max_health, 125.0, 0.01, "+25 max health")
	check_near(box.player.health.current, 75.0, 0.01, "healed 25 on top of carried health")
	check_near(run.pending_heal, 0.0, 0.001, "heal applied once")


func _encounter_with(stacks: Dictionary) -> Encounter:
	var encounter := (load("res://scenes/encounter/encounter.tscn") as PackedScene).instantiate() as Encounter
	var data := encounter.data.duplicate() as EncounterData
	data.random_seed = 42
	data.spawn_table = []  # no timed spawns: the test places enemies itself
	encounter.data = data
	var run := RunState.new(expedition, 7)
	for id: StringName in stacks:
		run.stacks[id] = stacks[id]
	encounter.run_state = run
	add_node(encounter)
	encounter.player.auto_weapon.set_physics_process(false)
	return encounter
