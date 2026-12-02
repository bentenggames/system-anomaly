extends TestSuite
## Rewards, treasure, events, merchant, rest, healing and settlement rules.

const EXPEDITION := "res://data/expeditions/goblin_caverns.tres"

var expedition: ExpeditionData


func before_each() -> void:
	expedition = load(EXPEDITION) as ExpeditionData


## A run standing on a node of `type` (bypassing map rules on purpose).
func run_at(type: MapNode.Type, run_seed: int = 11) -> RunState:
	var run := RunState.new(expedition, run_seed)
	var id := run.map.start_nodes()[0]
	run.map.node(id).type = type
	run.current_node = id
	run.visited.append(id)
	return run


func _upgrade(id: StringName) -> UpgradeData:
	for upgrade in expedition.upgrade_pool:
		if upgrade.id == id:
			return upgrade
	return null


func test_fight_gold_is_in_range_and_deterministic() -> void:
	var combat := run_at(MapNode.Type.COMBAT)
	var gold := RunRules.fight_gold(combat)
	check(gold >= expedition.combat_gold.x and gold <= expedition.combat_gold.y, "combat gold in range")
	check_eq(RunRules.fight_gold(combat), gold, "same node, same gold")
	var elite := RunRules.fight_gold(run_at(MapNode.Type.ELITE))
	check(elite >= expedition.elite_gold.x and elite <= expedition.elite_gold.y, "elite gold in range")


func test_elite_offers_lean_rarer() -> void:
	var rare_combat := 0
	var rare_elite := 0
	for s in 150:
		for upgrade in run_at(MapNode.Type.COMBAT, s).get_offer():
			rare_combat += 1 if upgrade.rarity == UpgradeData.Rarity.RARE else 0
		for upgrade in run_at(MapNode.Type.ELITE, s).get_offer():
			rare_elite += 1 if upgrade.rarity == UpgradeData.Rarity.RARE else 0
	check(rare_elite > rare_combat * 1.5, "elites offer more rares (%d vs %d)" % [rare_elite, rare_combat])


func test_treasure_gives_gold_and_an_upgrade() -> void:
	var run := run_at(MapNode.Type.TREASURE)
	var found := RunRules.open_treasure(run)
	check(run.gold >= expedition.treasure_gold.x and run.gold <= expedition.treasure_gold.y, "treasure gold in range")
	check(found["upgrade"] != null and run.picks.size() == 1, "a free upgrade")


func test_event_costs_chances_and_health_floor() -> void:
	var run := run_at(MapNode.Type.EVENT)
	var bet := EventOptionData.new()
	bet.gold_cost = 20
	bet.gold = 50
	bet.chance = 0.5
	bet.result_text = "win"
	bet.fail_text = "lose"
	check(not RunRules.can_pick_option(run, bet), "cannot afford a 20 gold bet with 0 gold")
	run.gold = 20
	var text := RunRules.resolve_event(run, bet)
	check(run.gold == 0 or run.gold == 50, "bet paid and resolved (%d gold)" % run.gold)
	var again := run_at(MapNode.Type.EVENT)
	again.gold = 20
	check_eq(RunRules.resolve_event(again, bet), text, "same node, same outcome (no reroll by reloading)")
	var hurt := EventOptionData.new()
	hurt.health = -500.0
	hurt.result_text = "ouch"
	var victim := run_at(MapNode.Type.EVENT)
	RunRules.resolve_event(victim, hurt)
	check_near(victim.current_health(), 1.0, 0.001, "events never kill (health floors at 1)")


func test_every_event_option_resolves() -> void:
	for event in expedition.events:
		for option in event.options:
			var run := run_at(MapNode.Type.EVENT)
			run.gold = 100
			var text := RunRules.resolve_event(run, option)
			check(text != "", "%s / %s produced a result" % [event.id, option.label])
			check(run.current_health() >= 1.0, "%s left the player alive" % event.id)


func test_merchant_buying() -> void:
	var run := run_at(MapNode.Type.MERCHANT)
	var stock := RunRules.merchant_stock(run)
	check_eq(stock.size(), expedition.merchant_offers + 1, "upgrades plus a healing draught")
	check(not RunRules.buy(run, 0), "cannot buy with no gold")
	run.gold = 200
	var price: int = stock[0]["price"]
	check(RunRules.buy(run, 0), "purchase succeeds")
	check_eq(run.gold, 200 - price, "gold deducted")
	check_eq(run.stacks_of(stock[0]["upgrade"].id), 1, "upgrade gained")
	check(not RunRules.buy(run, 0), "sold out")
	check(RunRules.merchant_stock(run)[0]["sold"], "marked sold")
	run.health = 40.0
	check(RunRules.buy(run, stock.size() - 1), "buy healing")
	check_near(run.current_health(), 40.0 + 100.0 * expedition.merchant_heal_fraction, 0.01, "healing draught heals")


func test_rest_heal_and_train() -> void:
	var run := run_at(MapNode.Type.REST)
	run.health = 30.0
	check_near(RunRules.rest(run), 35.0, 0.01, "rest heals 35% of max")
	run.health = 90.0
	check_near(RunRules.rest(run), 10.0, 0.01, "rest is clamped to max health")
	check(RunRules.train_options(run).is_empty(), "nothing to train yet")
	var gained := RunRules.train(run, null)
	check(gained != null and run.stacks_of(gained.id) == 1, "training without upgrades teaches a new one")
	var focus := _upgrade(&"sharpened_focus")
	run.gain_upgrade(focus)
	check(focus in RunRules.train_options(run), "owned upgrades can be trained")
	RunRules.train(run, focus)
	check_eq(run.stacks_of(focus.id), 2, "trained +1 level")


func test_post_fight_heal_is_ten_percent() -> void:
	var run := run_at(MapNode.Type.COMBAT)
	run.health = 50.0
	run.heal_after_fight()
	check_near(run.health, 60.0, 0.01, "10% of max restored")


func test_settlement_rules() -> void:
	var cases := {RunState.Outcome.VICTORY: [101, 57], RunState.Outcome.EXTRACTED: [101, 57], RunState.Outcome.DEFEAT: [25, 0]}
	for outcome: RunState.Outcome in cases:
		var save := SaveData.new()
		var run := run_at(MapNode.Type.COMBAT)
		run.xp = 101
		run.gold = 57
		run.gain_upgrade(_upgrade(&"quickcast"))
		var config := load("res://data/character/character_config.tres") as CharacterConfig
		check(Settlement.settle(save, run, config).is_empty(), "an expedition in progress cannot be settled")
		run.outcome = outcome
		var summary := Settlement.settle(save, run, config)
		check_eq([save.character.total_xp, save.character.gold], cases[outcome], "banked XP and gold for outcome %d" % outcome)
		check(not summary.is_empty() and save.history.size() == 1, "history recorded")
		check(Settlement.settle(save, run, config).is_empty(), "settled exactly once")
		check_eq([save.character.total_xp, save.character.gold], cases[outcome], "no double rewards")
		check(not save.to_dict().has("upgrades"), "temporary upgrades are never banked")
