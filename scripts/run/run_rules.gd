class_name RunRules
extends RefCounted
## Rules for map nodes outside combat: fight rewards, treasure, mystery events,
## merchant, rest stops and extraction. Pure functions over RunState and data; every
## roll uses the node's own seed, so revisiting a node's screen cannot reroll it.

const MIN_EVENT_HEALTH := 1.0


static func _node_rng(run: RunState, salt: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run.current().node_seed, salt])
	return rng


## Gold for winning the current fight (combat, elite or boss).
static func fight_gold(run: RunState) -> int:
	var n := run.current()
	var rng := _node_rng(run, "gold")
	match n.type:
		MapNode.Type.ELITE:
			return rng.randi_range(run.expedition.elite_gold.x, run.expedition.elite_gold.y)
		MapNode.Type.BOSS:
			return run.expedition.boss_gold
	return rng.randi_range(run.expedition.combat_gold.x, run.expedition.combat_gold.y)


## Random upgrade the player can still take, rolled with `weights`. Null if none left.
static func random_upgrade(run: RunState, weights: PackedFloat32Array, salt: String, min_rarity: int = 0) -> UpgradeData:
	var pool: Array[UpgradeData] = []
	for upgrade in run.expedition.upgrade_pool:
		if upgrade.rarity >= min_rarity:
			pool.append(upgrade)
	var offer := UpgradeSystem.roll_offer(pool, run.stacks, 1, weights, _node_rng(run, salt))
	if offer.is_empty() and min_rarity > 0:
		return random_upgrade(run, weights, salt, 0)
	return offer[0] if not offer.is_empty() else null


## Treasure chest: gold plus a free upgrade (leaning rare). Returns what was found.
static func open_treasure(run: RunState) -> Dictionary:
	var rng := _node_rng(run, "treasure")
	var gold := rng.randi_range(run.expedition.treasure_gold.x, run.expedition.treasure_gold.y)
	run.gold += gold
	var upgrade := random_upgrade(run, run.expedition.elite_rarity_weights, "treasure_upgrade")
	if upgrade != null:
		run.gain_upgrade(upgrade)
	return {"gold": gold, "upgrade": upgrade}


## The mystery event at the current node (deterministic per node).
static func event_for(run: RunState) -> MysteryEventData:
	var events := run.expedition.events
	return events[_node_rng(run, "event").randi_range(0, events.size() - 1)]


static func can_pick_option(run: RunState, option: EventOptionData) -> bool:
	return run.gold >= option.gold_cost


## Applies an event option and returns the text describing what happened.
static func resolve_event(run: RunState, option: EventOptionData) -> String:
	if not can_pick_option(run, option):
		return "You cannot afford that."
	run.gold -= option.gold_cost
	var success := _node_rng(run, "event_roll:" + option.label).randf() < option.chance
	var lines: PackedStringArray = []
	if success:
		lines.append(option.result_text)
		if option.gold != 0:
			run.gold = maxi(run.gold + option.gold, 0)
			lines.append("%+d gold" % option.gold)
		if option.health != 0.0:
			lines.append("%+d health" % roundi(run.change_health(option.health, MIN_EVENT_HEALTH)))
		if option.heal_fraction > 0.0:
			lines.append("+%d health" % roundi(run.change_health(run.max_health() * option.heal_fraction)))
		if option.upgrade_tier > 0:
			var weights := run.expedition.rarity_weights if option.upgrade_tier == 1 else run.expedition.elite_rarity_weights
			var upgrade := random_upgrade(run, weights, "event_upgrade:" + option.label, maxi(option.upgrade_tier - 1, 0))
			if upgrade != null:
				run.gain_upgrade(upgrade)
				lines.append("Gained %s: %s" % [upgrade.display_name, upgrade.description])
	else:
		lines.append(option.fail_text)
		if option.fail_gold != 0:
			run.gold = maxi(run.gold + option.fail_gold, 0)
			lines.append("%+d gold" % option.fail_gold)
		if option.fail_health != 0.0:
			lines.append("%+d health" % roundi(run.change_health(option.fail_health, MIN_EVENT_HEALTH)))
	return "\n".join(lines)


## Merchant stock: upgrades priced by rarity, plus a healing draught (index -1 = heal).
## The upgrades are rolled once per node and remembered, so the stock never changes
## during the visit (or after resuming a saved expedition).
static func merchant_stock(run: RunState) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	if not run.merchant_stocks.has(run.current_node):
		var rolled := UpgradeSystem.roll_offer(run.expedition.upgrade_pool, run.stacks, run.expedition.merchant_offers,
			run.expedition.rarity_weights, _node_rng(run, "stock"))
		var ids: Array[StringName] = []
		for upgrade in rolled:
			ids.append(upgrade.id)
		run.merchant_stocks[run.current_node] = ids
	var offer: Array[UpgradeData] = []
	for id: StringName in run.merchant_stocks[run.current_node]:
		var upgrade := run.upgrade_by_id(id)
		if upgrade != null:
			offer.append(upgrade)
	var sold: Array = run.sold.get(run.current_node, [])
	for i in offer.size():
		var upgrade := offer[i]
		items.append({"upgrade": upgrade, "price": run.expedition.merchant_prices[upgrade.rarity], "sold": i in sold})
	items.append({"upgrade": null, "price": run.expedition.merchant_heal_price, "sold": -1 in sold,
		"heal_fraction": run.expedition.merchant_heal_fraction})
	return items


## Buys merchant item `index` (last index = healing). Returns false if not possible.
static func buy(run: RunState, index: int) -> bool:
	var stock := merchant_stock(run)
	if index < 0 or index >= stock.size():
		return false
	var item := stock[index]
	if item["sold"] or run.gold < item["price"]:
		return false
	var upgrade: UpgradeData = item["upgrade"]
	if upgrade != null and run.stacks_of(upgrade.id) >= upgrade.max_stacks:
		return false
	run.gold -= item["price"]
	var key := index if upgrade != null else -1
	var sold: Array = run.sold.get(run.current_node, [])
	sold.append(key)
	run.sold[run.current_node] = sold
	if upgrade != null:
		run.gain_upgrade(upgrade)
	else:
		run.change_health(run.max_health() * float(item["heal_fraction"]))
	return true


## Rest stop: heal. Returns health restored.
static func rest(run: RunState) -> float:
	return run.change_health(run.max_health() * run.expedition.rest_heal_fraction)


## Rest stop: owned upgrades that can be trained (+1 stack).
static func train_options(run: RunState) -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for entry in run.owned():
		var upgrade: UpgradeData = entry["upgrade"]
		if entry["stacks"] < upgrade.max_stacks:
			result.append(upgrade)
	return result


## Rest stop: +1 stack of an owned upgrade; with nothing to train, a random upgrade.
static func train(run: RunState, upgrade: UpgradeData) -> UpgradeData:
	if upgrade == null or not upgrade in train_options(run):
		upgrade = random_upgrade(run, run.expedition.rarity_weights, "train")
	if upgrade != null:
		run.gain_upgrade(upgrade)
	return upgrade
