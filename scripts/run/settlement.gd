class_name Settlement
extends RefCounted
## Banks an ended expedition into the permanent character, exactly once per run id.
##   Earned XP = collected XP plus the talent bonus, applied once to the total.
##   Victory (boss) / extraction: 100% of earned XP and carried gold.
##   Defeat (or abandoning): 25% of earned XP (rounded down), no gold.
## Banked XP raises the character's level; banked gold becomes spendable in town.
## Temporary upgrades are never banked. The active run is cleared in the same change,
## so the caller's single save write commits the settlement and the run's end together.

const DEATH_XP_FRACTION := 0.25


## Applies `run` (outcome must be set) to `save`. Returns the summary, or an empty
## dictionary if this run id was already settled.
static func settle(save: SaveData, run: RunState, config: CharacterConfig) -> Dictionary:
	if run.outcome == RunState.Outcome.IN_PROGRESS or run.run_id in save.settled_run_ids:
		return {}
	var character := save.character
	var earned := run.earned_xp()
	var banked_xp := earned
	var banked_gold := run.gold
	var result_name := "victory"
	match run.outcome:
		RunState.Outcome.DEFEAT:
			banked_xp = floori(earned * DEATH_XP_FRACTION)
			banked_gold = 0
			result_name = "defeat"
			character.stats["defeats"] += 1
		RunState.Outcome.EXTRACTED:
			result_name = "extracted"
			character.stats["extractions"] += 1
		_:
			character.stats["victories"] += 1
	character.stats["expeditions"] += 1
	var level_before := character.level
	character.add_xp(banked_xp, config)
	character.gold += banked_gold
	var summary := {
		"run_id": run.run_id, "dungeon": run.expedition.display_name, "rank": run.expedition.rank,
		"result": result_name, "floor": run.floor_number(), "floors": run.floor_count(),
		"fights_won": run.fights_won, "kills": run.kills, "time": snappedf(run.time, 0.1),
		"xp_collected": run.xp, "xp_talent": earned - run.xp, "xp_earned": earned, "xp_banked": banked_xp,
		"gold_earned": run.gold, "gold_banked": banked_gold, "level_before": level_before, "level_after": character.level,
		"upgrades": run.upgrade_summary(), "date": Time.get_datetime_string_from_system(false, true),
	}
	_record(save, run.run_id, summary)
	return summary


## Closes a saved expedition that could not be restored (e.g. its data no longer
## validates). It is treated like abandoning it: 25% of its collected XP, no gold.
static func settle_unrestorable(save: SaveData, run_data: Dictionary, reason: String, config: CharacterConfig) -> Dictionary:
	var run_id := str(run_data.get("run_id", "unknown-run"))
	if run_id in save.settled_run_ids:
		save.active_run = null
		return {}
	var xp_in: Variant = run_data.get("xp", 0)
	var collected := int(xp_in) if CharacterState._is_whole(xp_in) and int(xp_in) >= 0 else 0
	var banked_xp := floori(collected * DEATH_XP_FRACTION)
	var character := save.character
	var level_before := character.level
	character.stats["defeats"] += 1
	character.stats["expeditions"] += 1
	character.add_xp(banked_xp, config)
	var summary := {
		"run_id": run_id, "dungeon": str(run_data.get("expedition", "?")), "result": "lost", "reason": reason,
		"floor": 0, "floors": 0, "fights_won": 0, "kills": 0, "time": 0.0,
		"xp_collected": collected, "xp_talent": 0, "xp_earned": collected, "xp_banked": banked_xp,
		"gold_earned": 0, "gold_banked": 0, "level_before": level_before, "level_after": character.level,
		"upgrades": "", "date": Time.get_datetime_string_from_system(false, true),
	}
	_record(save, run_id, summary)
	return summary


static func _record(save: SaveData, run_id: String, summary: Dictionary) -> void:
	save.history.push_front(summary)
	if save.history.size() > SaveData.MAX_HISTORY:
		save.history.resize(SaveData.MAX_HISTORY)
	save.settled_run_ids.append(run_id)
	if save.settled_run_ids.size() > SaveData.MAX_SETTLED_IDS:
		save.settled_run_ids = save.settled_run_ids.slice(save.settled_run_ids.size() - SaveData.MAX_SETTLED_IDS)
	save.last_settled_run_id = run_id
	save.active_run = null
