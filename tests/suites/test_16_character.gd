extends TestSuite
## Permanent character (Milestone 4): level curve and growth, the Adventurer's
## Instinct talent, the town shop and equipment, and stat calculation consistency.

const CONFIG := "res://data/character/character_config.tres"

var config: CharacterConfig


func before_each() -> void:
	config = load(CONFIG) as CharacterConfig


func _item(id: StringName) -> ShopItemData:
	return config.item(id)


func test_level_curve_starts_at_100_and_grows_by_50() -> void:
	check_eq([config.xp_for_next_level(1), config.xp_for_next_level(2), config.xp_for_next_level(3)], [100, 150, 200], "XP per level")
	check_eq(config.total_xp_for_level(4), 450, "100 + 150 + 200 to reach level 4")
	var c := CharacterState.create(config)
	check_eq(c.level, 1, "new characters start at level 1")
	check_eq(c.add_xp(99, config), 0, "99 XP is not enough")
	check_eq(c.add_xp(1, config), 1, "100 XP reaches level 2")
	check_eq([c.level, c.xp], [2, 0], "XP toward the next level resets")
	check_eq(c.add_xp(350, config), 2, "one large deposit can grant several levels")
	check_eq([c.level, c.xp, c.total_xp], [4, 0, 450], "level 4 after 450 XP in total")


func test_each_level_adds_5_health_and_1_bolt_damage() -> void:
	var c := CharacterState.create(config)
	c.add_xp(config.total_xp_for_level(3), config)
	var sheet := StatSheet.new()
	PlayerStats.build(sheet, config.player_data, config.weapon_data, config.ability_data, c.loadout(config))
	check_near(sheet.get_value(StatSheet.MAX_HEALTH), 110.0, 0.001, "level 3: 100 + 2 x 5 health")
	check_near(sheet.get_value(StatSheet.AUTO_DAMAGE), 12.0, 0.001, "level 3: 10 + 2 x 1 bolt damage")
	check_near(sheet.get_value(StatSheet.ACTIVE_DAMAGE), 40.0, 0.001, "Arcane Burst is not changed by levels")


func test_level_bonus_is_base_so_percent_upgrades_multiply_it() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var c := CharacterState.create(config)
	c.add_xp(config.total_xp_for_level(3), config)
	TownShop.buy(_rich(c), _item(&"emberglass_wand"))
	var sheet := StatSheet.new()
	PlayerStats.build(sheet, config.player_data, config.weapon_data, config.ability_data, c.loadout(config), expedition.upgrade_pool, {&"sharpened_focus": 1})
	# (10 base + 2 levels + 2 wand) x (1 + 25% Sharpened Focus)
	check_near(sheet.get_value(StatSheet.AUTO_DAMAGE), 17.5, 0.001, "(base + flat) x (1 + percent)")


func test_player_in_a_fight_and_run_state_agree_on_max_health() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var c := CharacterState.create(config)
	c.add_xp(config.total_xp_for_level(5), config)
	var run := RunState.new(expedition, 11, null, c.loadout(config))
	run.gain_upgrade(run.upgrade_by_id(&"vitality"))
	var encounter := (load("res://scenes/encounter/encounter.tscn") as PackedScene).instantiate() as Encounter
	encounter.data = expedition.combat_pool[0]
	encounter.run_state = run
	add_node(encounter)
	await physics_frames(1)
	check_near(run.max_health(), 145.0, 0.001, "100 + 4 levels x 5 + Vitality 25")
	check_near(encounter.player.health.max_health, run.max_health(), 0.001, "the fight uses the same maximum")
	check_near(encounter.player.stats.get_value(StatSheet.AUTO_DAMAGE), 14.0, 0.001, "level 5 bolt damage in the fight")


func test_talent_adds_ten_percent_once_to_the_total() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var run := RunState.new(expedition, 3, null, CharacterState.create(config).loadout(config))
	check(run.loadout.talent != null and run.loadout.talent.id == &"adventurers_instinct", "the starting talent is in the loadout")
	for case: Array in [[0, 0], [9, 9], [10, 11], [41, 45], [100, 110], [333, 366]]:
		run.xp = case[0]
		check_eq(run.earned_xp(), case[1], "%d XP collected" % case[0])
	run.xp = 100
	run.outcome = RunState.Outcome.VICTORY
	var save := SaveData.new(config)
	Settlement.settle(save, run, config)
	check_eq(save.character.total_xp, 110, "banked once: 110, not 121")
	var plain := RunState.new(expedition, 3)
	plain.xp = 100
	check_eq(plain.earned_xp(), 100, "no talent, no bonus")


func test_settlement_levels_up_and_summarises() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var save := SaveData.new(config)
	var run := RunState.new(expedition, 5, null, save.character.loadout(config))
	run.xp = 300
	run.gold = 80
	run.outcome = RunState.Outcome.EXTRACTED
	var summary := Settlement.settle(save, run, config)
	check_eq(summary["xp_earned"], 330, "300 + 10% talent")
	check_eq([summary["level_before"], summary["level_after"]], [1, 3], "330 XP: level 1 -> 3")
	check_eq([save.character.level, save.character.xp, save.character.gold], [3, 80, 80], "80 XP into level 3, 80 gold")
	check(RoomPanels.level_line(save.character, config, 1).begins_with("LEVEL UP!  1 → 3"), "level-up line")


func test_shop_buys_once_with_enough_gold_and_equips_weapons() -> void:
	var c := CharacterState.create(config)
	var wand := _item(&"emberglass_wand")
	check_eq(c.weapon, &"apprentice_wand", "starts with the apprentice wand equipped")
	check(not TownShop.buy(c, wand), "cannot buy without gold")
	c.gold = wand.price + 5
	check(TownShop.buy(c, wand), "bought")
	check_eq([c.gold, c.weapon], [5, &"emberglass_wand"], "gold spent; new weapon equipped")
	c.gold = 1000
	check(not TownShop.buy(c, wand), "cannot buy the same item twice")
	check_eq(c.gold, 1000, "no gold taken for a refused purchase")
	check(TownShop.equip(c, _item(&"apprentice_wand")), "swap back")
	check(not c.active_item_ids(config).has(&"emberglass_wand"), "only the equipped weapon applies")
	check(not TownShop.equip(c, _item(&"burst_resonance")), "skills cannot go in the weapon slot")


func test_skill_upgrade_applies_and_respects_the_cooldown_floor() -> void:
	var expedition := load("res://data/expeditions/goblin_caverns.tres") as ExpeditionData
	var c := _rich(CharacterState.create(config))
	check(TownShop.buy(c, _item(&"burst_resonance")), "skill learned")
	var sheet := StatSheet.new()
	PlayerStats.build(sheet, config.player_data, config.weapon_data, config.ability_data, c.loadout(config))
	check_near(sheet.get_value(StatSheet.ACTIVE_DAMAGE), 50.0, 0.001, "Burst 40 -> 50")
	check_near(sheet.get_value(StatSheet.ACTIVE_COOLDOWN), 7.0, 0.001, "Burst cooldown 8 -> 7 s")
	PlayerStats.build(sheet, config.player_data, config.weapon_data, config.ability_data, c.loadout(config), expedition.upgrade_pool, {&"arcane_mastery": 3})
	check_near(sheet.get_value(StatSheet.ACTIVE_COOLDOWN), 4.0, 0.001, "cooldown never below 50% of 8 s")


func test_town_shop_saves_purchases_and_shows_the_character() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.save.character.gold = 400
	main.town.show_tab("shop")
	check(not main.town.item_buttons[&"emberglass_wand"].disabled, "affordable item can be bought")
	check(main.buy_item(&"emberglass_wand"), "bought through the game flow")
	check(not main.buy_item(&"emberglass_wand"), "not twice")
	check(main.town.item_buttons[&"emberglass_wand"].disabled, "button shows it is owned")
	check(main.buy_item(&"burst_resonance"), "skill bought")
	main = await FlowDriver.relaunch(self, main)
	check_eq(main.save.character.gold, 50, "400 - 150 - 200 persisted")
	check_eq(main.save.character.weapon, &"emberglass_wand", "equipment persisted")
	check(main.save.character.owns(&"burst_resonance"), "skill persisted")
	main.town.show_tab("character")
	var text := ""
	for child in main.town._content.get_children():
		if child is Label:
			text += (child as Label).text + "\n"
	check(text.contains("Magic Bolt 12 damage"), "character sheet shows the wand bonus")
	check(text.contains("Adventurer's Instinct"), "character sheet shows the talent")
	check(main.equip_item(&"apprentice_wand"), "equip from the game flow")
	main.enter_dungeon(0, 7)
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(1)
	check_near(main.encounter.player.stats.get_value(StatSheet.AUTO_DAMAGE), 10.0, 0.001, "the equipped wand is what applies")
	check_near(main.encounter.player.stats.get_value(StatSheet.ACTIVE_DAMAGE), 50.0, 0.001, "the learned skill applies")


func test_new_expedition_keeps_the_character_but_not_the_upgrades() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.save.character.add_xp(250, main.character_config)
	main.enter_dungeon(0, 21)
	check_eq(main.run.loadout.level, 3, "the expedition starts with the character's level")
	main.run.gain_upgrade(main.run.upgrade_by_id(&"quickcast"))
	main.select_node(main.run.available_nodes()[0])
	await physics_frames(1)
	main.set_paused(true)
	main.abandon_run()
	main.choose_option(main.node_option_labels().size() - 1)
	main.enter_dungeon(0, 22)
	check_eq(main.run.owned().size(), 0, "temporary upgrades are gone")
	check_eq(main.run.loadout.level, 3, "the level stays")
	check_near(main.run.max_health(), 110.0, 0.001, "level health applies")


func test_enter_dungeon_is_refused_during_an_expedition() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.enter_dungeon(0, 31)
	var run_id := main.run.run_id
	main.enter_dungeon(0, 32)
	check_eq(main.run.run_id, run_id, "the expedition in progress is kept")


func test_character_data_is_valid() -> void:
	var player := (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	check(config.player_data == player.data and config.weapon_data == player.weapon_data and config.ability_data == player.ability_data,
		"the town shows stats from the same data the player uses")
	player.free()
	check(config.starting_talent != null and config.starting_talent.xp_bonus > 0.0, "starting talent")
	check(config.starting_weapon != null and config.starting_weapon.kind == ShopItemData.Kind.WEAPON, "starting weapon")
	var ids := {}
	var kinds := {}
	for item in config.all_items():
		check(not ids.has(item.id), "duplicate item id %s" % item.id)
		ids[item.id] = true
		check(item.display_name != "" and item.description != "" and item.price >= 0, "%s has text and a price" % item.id)
		for modifier in item.modifiers:
			check(modifier.stat in StatSheet.ALL_STATS, "%s uses unknown stat %s" % [item.id, modifier.stat])
	for item in config.shop_items:
		kinds[item.kind] = true
		check(item.price > 0 and not item.modifiers.is_empty(), "%s costs gold and does something" % item.id)
	check(kinds.has(ShopItemData.Kind.WEAPON) and kinds.has(ShopItemData.Kind.SKILL), "the shop sells a weapon and a skill")


func _rich(c: CharacterState) -> CharacterState:
	c.gold = 10000
	return c
