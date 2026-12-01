class_name RunState
extends RefCounted
## State of one expedition (temporary): which room, carried-over health, upgrade
## stacks, totals and the pending upgrade offer. Owned by the game flow controller;
## combat entities only read it. Nothing here is permanent progression.

var expedition: ExpeditionData
var seed: int
var room_index: int = 0
## Health carried between rooms; negative means "start at full health".
var health: float = -1.0
var stacks: Dictionary[StringName, int] = {}
var kills: int = 0
var xp: int = 0
var time: float = 0.0
var rooms_cleared: int = 0
## Healing granted by upgrades (Vitality), applied when the next room starts, once
## the new max health is known.
var pending_heal: float = 0.0
## Offer shown on the reward screen. Kept until a choice is made: never rerolled.
var pending_offer: Array[UpgradeData] = []


func _init(p_expedition: ExpeditionData, p_seed: int) -> void:
	expedition = p_expedition
	seed = p_seed


func current_encounter() -> EncounterData:
	return expedition.encounters[room_index]


func room_count() -> int:
	return expedition.encounters.size()


func is_last_room() -> bool:
	return room_index >= room_count() - 1


func stacks_of(upgrade_id: StringName) -> int:
	return stacks.get(upgrade_id, 0)


## Records a finished room's results and the player's remaining health.
func record_room(encounter: Encounter) -> void:
	kills += encounter.kills
	xp += encounter.xp
	time += encounter.elapsed
	health = encounter.player.health.current


## After a won room: heal a fraction of max health (health otherwise carries over).
func heal_after_clear(max_health: float) -> void:
	rooms_cleared += 1
	health = minf(health + max_health * expedition.heal_on_clear_fraction, max_health)


## The current offer; rolled once per room from a deterministic per-room seed.
func get_offer() -> Array[UpgradeData]:
	if pending_offer.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed, room_index, "offer"])
		pending_offer = UpgradeSystem.roll_offer(expedition.upgrade_pool, stacks, expedition.offer_count, expedition.rarity_weights, rng)
	return pending_offer


## Takes `upgrade` from the current offer and moves on to the next room.
func choose(upgrade: UpgradeData) -> void:
	stacks[upgrade.id] = stacks_of(upgrade.id) + 1
	pending_heal += upgrade.heal_on_pick
	# Replace rather than clear(): callers may still hold the old offer array.
	pending_offer = []
	room_index += 1


## Owned upgrades with their stack counts, in pool order (for UI).
func owned() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for upgrade in expedition.upgrade_pool:
		if stacks_of(upgrade.id) > 0:
			result.append({"upgrade": upgrade, "stacks": stacks_of(upgrade.id)})
	return result
