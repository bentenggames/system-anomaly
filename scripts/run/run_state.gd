class_name RunState
extends RefCounted
## One expedition (temporary): the generated map, position, carried-over health,
## upgrade stacks, unbanked XP/gold, a per-node log and pending choices. Owned by the
## game flow controller; combat entities only read it. Banking happens once, in
## Settlement. Nothing here is permanent progression: the character's level, talent
## and items arrive as a read-only Loadout snapshot taken when the expedition starts.
## RunSerializer saves it at every checkpoint so the expedition can be resumed.

enum Outcome { IN_PROGRESS, VICTORY, EXTRACTED, DEFEAT }
## Where a resumed expedition continues (the last safe checkpoint):
##   MAP: choosing the next room. FIGHT: at the start of the current fight (it restarts).
##   REWARD: a won fight's upgrade offer is waiting. ROOM: inside an unresolved room.
enum Phase { MAP, FIGHT, REWARD, ROOM }

const DEFAULT_PLAYER_DATA := "res://data/player/player_default.tres"

var expedition: ExpeditionData
var player_data: PlayerData
## The character's permanent bonuses, fixed for the whole expedition.
var loadout: Loadout
var seed: int
## Unique per expedition; settlement is applied at most once per id.
var run_id: String
var map: DungeonMap
## Current node id (-1 before the first choice).
var current_node: int = -1
var visited: Array[int] = []
## Health carried between nodes; negative means "full health".
var health: float = -1.0
var stacks: Dictionary[StringName, int] = {}
## Unbanked rewards.
var gold: int = 0
var xp: int = 0
var kills: int = 0
## Seconds spent in fights.
var time: float = 0.0
var fights_won: int = 0
var outcome: Outcome = Outcome.IN_PROGRESS
var phase: Phase = Phase.MAP
## Gold from the last won fight (shown again if the reward screen is resumed).
var last_fight_gold: int = 0
## Healing granted by upgrades (Vitality), applied when the next fight starts.
var pending_heal: float = 0.0
## Upgrade offer shown after a fight. Kept until chosen: never rerolled.
var pending_offer: Array[UpgradeData] = []
## Upgrade ids in the order they were gained (any source).
var picks: Array[StringName] = []
## One entry per visited node: type, name, damage_taken, health_after, gold, ...
var log: Array[Dictionary] = []
## Merchant purchases per node id (indices of sold-out items).
var sold: Dictionary = {}
## Merchant stock per node id (upgrade ids), rolled once on the first visit so buying
## an upgrade's last level cannot change what the merchant offers.
var merchant_stocks: Dictionary = {}


## `p_map` is given when a saved expedition is restored; otherwise the map is generated.
func _init(p_expedition: ExpeditionData, p_seed: int, p_player_data: PlayerData = null, p_loadout: Loadout = null, p_map: DungeonMap = null) -> void:
	expedition = p_expedition
	seed = p_seed
	player_data = p_player_data if p_player_data != null else load(DEFAULT_PLAYER_DATA) as PlayerData
	loadout = p_loadout if p_loadout != null else Loadout.new()
	run_id = "%s-%d-%d" % [expedition.id, seed, Time.get_ticks_usec()]
	map = p_map if p_map != null else MapGenerator.generate(expedition, seed)


func current() -> MapNode:
	return map.node(current_node) if current_node >= 0 else null


## Nodes the player may pick next: the entrance row, or the current node's successors.
func available_nodes() -> PackedInt32Array:
	if outcome != Outcome.IN_PROGRESS:
		return PackedInt32Array()
	if current_node < 0:
		return map.start_nodes()
	return map.node(current_node).next


func can_select(id: int) -> bool:
	return id in available_nodes()


## Moves to `id` if it is a legal choice. Returns false (and changes nothing) otherwise.
func select(id: int) -> bool:
	if not can_select(id):
		return false
	current_node = id
	visited.append(id)
	pending_offer = []
	phase = Phase.FIGHT if current().is_fight() else Phase.ROOM
	return true


## The current room is finished; the next step is choosing a room on the map.
func complete_node() -> void:
	phase = Phase.MAP


func current_encounter() -> EncounterData:
	var n := current()
	return n.encounter if n != null else null


func is_boss_node() -> bool:
	var n := current()
	return n != null and n.type == MapNode.Type.BOSS


## 1-based floor for the HUD (the boss is the last floor).
func floor_number() -> int:
	return (current().row if current() != null else 0) + 1


func floor_count() -> int:
	return map.row_count()


func stacks_of(upgrade_id: StringName) -> int:
	return stacks.get(upgrade_id, 0)


## Max health with the loadout and current upgrades (same PlayerStats maths as the player).
func max_health() -> float:
	var sheet := StatSheet.new()
	PlayerStats.build(sheet, player_data, null, null, loadout, expedition.upgrade_pool, stacks)
	return sheet.get_value(StatSheet.MAX_HEALTH)


## XP this expedition is worth: collected XP plus the talent bonus, applied once to
## the total and rounded down. Settlement banks this (all of it, or 25% on a defeat).
func earned_xp() -> int:
	return floori(xp * (1.0 + loadout.xp_bonus()) + 0.000001)


func upgrade_by_id(id: StringName) -> UpgradeData:
	for upgrade in expedition.upgrade_pool:
		if upgrade.id == id:
			return upgrade
	return null


func current_health() -> float:
	return max_health() if health < 0.0 else health


## Changes carried health (clamped to [min_health, max]). Returns the actual change.
func change_health(amount: float, min_health: float = 1.0) -> float:
	var before := current_health()
	health = clampf(before + amount, minf(min_health, before), max_health())
	return health - before


## Records a finished fight: totals, remaining health and a log entry.
func record_fight(encounter: Encounter, damage_taken: float) -> void:
	kills += encounter.kills
	xp += encounter.xp
	time += encounter.elapsed
	health = encounter.player.health.current
	log.append({"type": current().type, "name": encounter.data.display_name, "damage_taken": damage_taken,
		"health_after": health, "time": encounter.elapsed, "won": encounter.result == Encounter.Result.VICTORY})


## After a won fight: heal a fraction of max health.
func heal_after_fight() -> void:
	fights_won += 1
	change_health(max_health() * expedition.heal_on_clear_fraction)


## The post-fight offer (elites lean rarer), rolled once per node from its seed.
func get_offer() -> Array[UpgradeData]:
	if pending_offer.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed, current_node, "offer"])
		var elite := current() != null and current().type == MapNode.Type.ELITE
		var weights := expedition.elite_rarity_weights if elite else expedition.rarity_weights
		pending_offer = UpgradeSystem.roll_offer(expedition.upgrade_pool, stacks, expedition.offer_count, weights, rng)
	return pending_offer


## Gains one stack of `upgrade` (from any source).
func gain_upgrade(upgrade: UpgradeData) -> void:
	stacks[upgrade.id] = stacks_of(upgrade.id) + 1
	pending_heal += upgrade.heal_on_pick
	picks.append(upgrade.id)


## Takes `upgrade` from the post-fight offer.
func choose(upgrade: UpgradeData) -> void:
	gain_upgrade(upgrade)
	# Replace rather than clear(): callers may still hold the old offer array.
	pending_offer = []


## Owned upgrades with their stack counts, in pool order (for UI).
func owned() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for upgrade in expedition.upgrade_pool:
		if stacks_of(upgrade.id) > 0:
			result.append({"upgrade": upgrade, "stacks": stacks_of(upgrade.id)})
	return result


func upgrade_summary() -> String:
	var parts: PackedStringArray = []
	for entry in owned():
		var upgrade: UpgradeData = entry["upgrade"]
		parts.append("%s ×%d" % [upgrade.display_name, entry["stacks"]] if entry["stacks"] > 1 else upgrade.display_name)
	return ", ".join(parts) if not parts.is_empty() else "none"
