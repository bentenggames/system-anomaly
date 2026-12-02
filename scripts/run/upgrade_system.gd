class_name UpgradeSystem
extends RefCounted
## Upgrade offers and application. Pure functions over data, so they are easy to test.


## Upgrades from `pool` that can still be taken (stacks below max_stacks).
static func eligible(pool: Array[UpgradeData], stacks: Dictionary) -> Array[UpgradeData]:
	var result: Array[UpgradeData] = []
	for upgrade in pool:
		if int(stacks.get(upgrade.id, 0)) < upgrade.max_stacks:
			result.append(upgrade)
	return result


## Up to `count` distinct upgrades, drawn without replacement, weighted by rarity.
static func roll_offer(pool: Array[UpgradeData], stacks: Dictionary, count: int, rarity_weights: PackedFloat32Array, rng: RandomNumberGenerator) -> Array[UpgradeData]:
	var candidates := eligible(pool, stacks)
	var offer: Array[UpgradeData] = []
	while offer.size() < count and not candidates.is_empty():
		var total := 0.0
		for upgrade in candidates:
			total += _weight(upgrade, rarity_weights)
		var roll := rng.randf() * total
		var picked := candidates.size() - 1
		for i in candidates.size():
			roll -= _weight(candidates[i], rarity_weights)
			if roll <= 0.0:
				picked = i
				break
		offer.append(candidates[picked])
		candidates.remove_at(picked)
	return offer


static func _weight(upgrade: UpgradeData, rarity_weights: PackedFloat32Array) -> float:
	return rarity_weights[upgrade.rarity] if upgrade.rarity < rarity_weights.size() else 1.0


## Adds every owned upgrade's modifiers (once per stack) to `stats`.
static func apply(stats: StatSheet, pool: Array[UpgradeData], stacks: Dictionary) -> void:
	for upgrade in pool:
		var count := int(stacks.get(upgrade.id, 0))
		if count <= 0:
			continue
		for modifier in upgrade.modifiers:
			if modifier.flat != 0.0:
				stats.add_flat(modifier.stat, modifier.flat * count)
			if modifier.percent != 0.0:
				stats.add_percent(modifier.stat, modifier.percent * count)
