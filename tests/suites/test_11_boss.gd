extends TestSuite
## Goblin King: telegraphs, safe areas, vulnerability windows, phase 2, summons, victory.

const ENCOUNTER_SCENE := "res://scenes/encounter/encounter.tscn"
const BOSS_ROOM := "res://data/encounters/boss_goblin_king.tres"


func make_boss_room(invulnerable: bool = true, run_seed: int = 4242) -> Encounter:
	var encounter := (load(ENCOUNTER_SCENE) as PackedScene).instantiate() as Encounter
	var data := (load(BOSS_ROOM) as EncounterData).duplicate() as EncounterData
	data.random_seed = run_seed
	encounter.data = data
	add_node(encounter)
	encounter.player.debug_invulnerable = invulnerable
	encounter.player.auto_weapon.set_physics_process(false)
	return encounter


## Boss active and idle (MOVE), ready for a scripted attack.
func ready_king(encounter: Encounter) -> GoblinKingController:
	encounter.boss.activate_now()
	var king := encounter.boss.controller as GoblinKingController
	king.phase = GoblinKingController.Phase.MOVE
	king.phase_time = 0.0
	return king


## Places the player at `offset` from the boss and keeps them there.
func pin_player(encounter: Encounter, offset: Vector2) -> void:
	encounter.player.global_position = encounter.boss.global_position + offset
	encounter.player.reset_physics_interpolation()


func test_boss_room_has_only_boss_and_summons() -> void:
	var encounter := make_boss_room()
	var king := encounter.boss.controller as GoblinKingController
	var stray := [0]
	encounter.enemy_spawned.connect(func(_e: Enemy) -> void:
		if king.state_name() != "windup:summon":
			stray[0] += 1)
	await simulate(30.0)
	check(encounter.is_running(), "no time limit in the boss room")
	check_eq(stray[0], 0, "every non-boss enemy came from a Summon attack")
	check(king.attacks_started >= 5, "the king attacked repeatedly (%d)" % king.attacks_started)


func test_attacks_never_repeat_back_to_back() -> void:
	var encounter := make_boss_room()
	var king := encounter.boss.controller as GoblinKingController
	var sequence: Array[int] = []
	var last_started := 0
	for i in 60 * 45:
		if king.attacks_started != last_started:
			last_started = king.attacks_started
			sequence.append(king.attack)
		await tree.physics_frame
	var repeats := 0
	for i in range(1, sequence.size()):
		# A phase-2 double charge re-winds without starting a new attack, so this only
		# looks at attack starts.
		if sequence[i] == sequence[i - 1]:
			repeats += 1
	check(sequence.size() >= 8, "enough attacks observed (%d)" % sequence.size())
	check_eq(repeats, 0, "no attack twice in a row: %s" % [sequence])
	var kinds := {}
	for a in sequence:
		kinds[a] = true
	check(kinds.size() >= 3, "at least three different patterns used")


func test_every_attack_is_telegraphed() -> void:
	var encounter := make_boss_room(false)
	var king := ready_king(encounter)
	for attack: int in [GoblinKingController.Attack.CHARGE, GoblinKingController.Attack.VOLLEY, GoblinKingController.Attack.SLAM, GoblinKingController.Attack.SUMMON]:
		king.phase = GoblinKingController.Phase.MOVE
		pin_player(encounter, Vector2(0, 260))
		encounter.player.health.configure(100.0, 100.0)
		king.start_attack(attack as GoblinKingController.Attack)
		check(king._windup_time >= 0.75, "attack %d has a windup of at least 0.75 s" % attack)
		check(king.is_telegraphing(), "attack %d shows a telegraph" % attack)
		await simulate(0.5)
		check_near(encounter.player.health.current, 100.0, 0.01, "no damage during the first 0.5 s of attack %d" % attack)
		await simulate(3.0)


func test_volley_leaves_a_safe_gap() -> void:
	var encounter := make_boss_room(false)
	var king := ready_king(encounter)
	king.start_attack(GoblinKingController.Attack.VOLLEY)
	var angles := king.volley_angles(0)
	var cfg := king.cfg
	check_eq(angles.size(), cfg.volley_count - cfg.volley_gap, "gap projectiles removed")
	# Stand in the middle of the gap.
	pin_player(encounter, Vector2.from_angle(king.volley_gaps[0]) * 200.0)
	await simulate(cfg.volley_windup + 1.6)
	check_near(encounter.player.health.current, 100.0, 0.01, "standing in the gap is safe")
	king.phase = GoblinKingController.Phase.MOVE
	king.start_attack(GoblinKingController.Attack.VOLLEY)
	pin_player(encounter, Vector2.from_angle(king.volley_angles(0)[5]) * 200.0)
	await simulate(cfg.volley_windup + 1.6)
	check(encounter.player.health.current < 100.0, "standing on a spoke gets hit")


func test_slam_hurts_inside_only_and_always_leaves_an_escape() -> void:
	var encounter := make_boss_room(false)
	var king := ready_king(encounter)
	pin_player(encounter, Vector2(0, 250))
	king.start_attack(GoblinKingController.Attack.SLAM)
	encounter.player.global_position += Vector2(0, -1000)  # leave all zones (and the arena) at once
	encounter.player.global_position = encounter.player.global_position.clamp(encounter.arena.get_play_rect().position, encounter.arena.get_play_rect().end)
	var outside := true
	for p in king.slam_points:
		if encounter.player.global_position.distance_to(p) <= king.cfg.slam_radius + 20.0:
			outside = false
	await simulate(king.cfg.slam_delay + 0.2)
	if outside:
		check_near(encounter.player.health.current, 100.0, 0.01, "outside every zone: no damage")
	king.phase = GoblinKingController.Phase.MOVE
	pin_player(encounter, Vector2(0, 250))
	king.start_attack(GoblinKingController.Attack.SLAM)
	await simulate(king.cfg.slam_delay + 0.2)
	check_near(encounter.player.health.current, 100.0 - king.cfg.slam_damage, 0.01, "standing in the first zone takes slam damage")

	# Escape check over many patterns, in both phases: within ~80% of the time the
	# player can run (200 px/s), some point lies outside every zone.
	var unescapable := 0
	for trial in 200:
		king.stage = 1 + trial % 2
		king.phase = GoblinKingController.Phase.MOVE
		pin_player(encounter, Vector2(0, 250))
		king.start_attack(GoblinKingController.Attack.SLAM)
		var reach := 200.0 * king._windup_time * 0.8
		if not _has_escape(encounter.player.global_position, king.slam_points, king.cfg.slam_radius + Player.BODY_RADIUS, reach, encounter.arena.get_play_rect()):
			unescapable += 1
	check_eq(unescapable, 0, "every slam pattern leaves an escape route")


func _has_escape(from: Vector2, points: PackedVector2Array, radius: float, reach: float, area: Rect2) -> bool:
	for step in 72:
		var dir := Vector2.from_angle(TAU * step / 72.0)
		for k in range(1, 9):
			var p := from + dir * reach * k / 8.0
			if not area.has_point(p):
				break
			var blocked_path := false
			var safe := true
			for c in points:
				if p.distance_to(c) <= radius:
					safe = false
			if safe:
				# Make sure the straight path does not cross a zone it cannot have left yet:
				# only zones the player starts inside may be crossed.
				for c in points:
					if from.distance_to(c) > radius and Geometry2D.get_closest_point_to_segment(c, from, p).distance_to(c) <= radius:
						blocked_path = true
				if not blocked_path:
					return true
	return false


func test_charge_lane_can_be_sidestepped() -> void:
	var encounter := make_boss_room(false)
	var king := ready_king(encounter)
	pin_player(encounter, Vector2(0, 300))
	king.start_attack(GoblinKingController.Attack.CHARGE)
	for i in 120:
		if king.is_charge_locked():
			break
		await tree.physics_frame
	check(king.is_charge_locked(), "the lane locks before the charge")
	Input.action_press(&"move_right")
	await simulate(0.6)
	Input.action_release(&"move_right")
	await simulate(1.0)
	check_near(encounter.player.health.current, 100.0, 0.01, "sidestepping the locked lane avoids the charge")


func test_recovery_is_a_vulnerability_window() -> void:
	var encounter := make_boss_room()
	var king := ready_king(encounter)
	pin_player(encounter, Vector2(0, 300))
	king.start_attack(GoblinKingController.Attack.SLAM)
	await simulate(king._windup_time + 0.05)
	check_eq(king.phase, GoblinKingController.Phase.RECOVER, "recovering after the slam")
	check(encounter.boss.is_vulnerable(), "vulnerable while recovering")
	check(not encounter.boss.can_deal_contact_damage(), "harmless to touch while recovering")
	var before := encounter.boss.health.current
	encounter.boss.take_hit(100.0)
	check_near(before - encounter.boss.health.current, 150.0, 0.01, "+50% damage in the window")
	await simulate(king._recover_time + 0.1)
	check(not encounter.boss.is_vulnerable(), "the window closes")
	before = encounter.boss.health.current
	encounter.boss.take_hit(100.0)
	check_near(before - encounter.boss.health.current, 100.0, 0.01, "normal damage outside the window (never immune)")


func test_phase_two_starts_once_at_half_health() -> void:
	var encounter := make_boss_room()
	var king := ready_king(encounter)
	var boss := encounter.boss
	boss.take_hit(boss.health.max_health * 0.4)
	await simulate(2.0)
	check_eq(king.stage, 1, "still phase 1 at 60% health")
	boss.take_hit(boss.health.max_health * 0.15)
	var roars := 0
	var was_roaring := false
	for i in 60 * 12:
		var roaring := king.phase == GoblinKingController.Phase.ROAR
		if roaring and not was_roaring:
			roars += 1
		was_roaring = roaring
		await tree.physics_frame
	check_eq(king.stage, 2, "phase 2 at 45% health")
	check_eq(roars, 1, "the roar happens exactly once")
	check(king.tempo() < 1.0, "phase 2 is faster")
	king.phase = GoblinKingController.Phase.MOVE
	king.start_attack(GoblinKingController.Attack.SLAM)
	check_eq(king.slam_points.size(), king.cfg.slam_count.y, "phase 2 slams use more zones")


func test_summons_are_capped() -> void:
	var encounter := make_boss_room()
	var king := ready_king(encounter)
	for i in 6:
		king.phase = GoblinKingController.Phase.MOVE
		king.start_attack(GoblinKingController.Attack.SUMMON)
		await simulate(king._windup_time + 0.1)
	check(king.count_adds() <= king.cfg.max_adds, "adds never exceed the cap (%d)" % king.count_adds())
	check(king.count_adds() >= 4, "summons happened")


func test_killing_the_king_wins_once() -> void:
	var encounter := make_boss_room()
	ready_king(encounter)
	var results: Array[int] = []
	encounter.finished.connect(func(r: Encounter.Result) -> void: results.append(r))
	encounter.boss.take_hit(100000.0)
	await simulate(0.5)
	check_eq(results, [Encounter.Result.VICTORY], "victory exactly once")
	encounter.player.debug_invulnerable = false
	encounter.player.take_damage(1000.0)
	await simulate(0.2)
	check_eq(results, [Encounter.Result.VICTORY], "no defeat after the king falls")
