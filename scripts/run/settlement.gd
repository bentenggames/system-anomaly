class_name Settlement
extends RefCounted
## Banks an ended expedition into the save, exactly once per run id.
##   Victory (boss) / extraction: 100% of unbanked XP and gold.
##   Defeat: 25% of XP (rounded down), no gold.
## Temporary upgrades are never banked.

const DEATH_XP_FRACTION := 0.25


## Applies `run` (outcome must be set) to `save`. Returns the summary, or an empty
## dictionary if this run id was already settled.
static func settle(save: SaveData, run: RunState) -> Dictionary:
	if run.outcome == RunState.Outcome.IN_PROGRESS or run.run_id in save.settled_run_ids:
		return {}
	var banked_xp := run.xp
	var banked_gold := run.gold
	var result_name := "victory"
	match run.outcome:
		RunState.Outcome.DEFEAT:
			banked_xp = floori(run.xp * DEATH_XP_FRACTION)
			banked_gold = 0
			result_name = "defeat"
			save.stats["defeats"] += 1
		RunState.Outcome.EXTRACTED:
			result_name = "extracted"
			save.stats["extractions"] += 1
		_:
			save.stats["victories"] += 1
	save.stats["expeditions"] += 1
	save.bank["xp"] += banked_xp
	save.bank["gold"] += banked_gold
	var summary := {
		"run_id": run.run_id, "dungeon": run.expedition.display_name, "rank": run.expedition.rank,
		"result": result_name, "floor": run.floor_number(), "floors": run.floor_count(),
		"fights_won": run.fights_won, "kills": run.kills, "time": snappedf(run.time, 0.1),
		"xp_earned": run.xp, "gold_earned": run.gold, "xp_banked": banked_xp, "gold_banked": banked_gold,
		"upgrades": run.upgrade_summary(), "date": Time.get_datetime_string_from_system(false, true),
	}
	save.history.push_front(summary)
	if save.history.size() > SaveData.MAX_HISTORY:
		save.history.resize(SaveData.MAX_HISTORY)
	save.settled_run_ids.append(run.run_id)
	if save.settled_run_ids.size() > SaveData.MAX_SETTLED_IDS:
		save.settled_run_ids = save.settled_run_ids.slice(save.settled_run_ids.size() - SaveData.MAX_SETTLED_IDS)
	return summary
