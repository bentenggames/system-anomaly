class_name SaveData
extends RefCounted
## Plain, versioned save contents (serialised as one JSON envelope).
## Minimal for Milestone 3: settings, banked rewards, expedition history and the ids
## of settled runs. Full character progression arrives in Milestone 4.

const SCHEMA_VERSION := 1
const MAX_HISTORY := 30
const MAX_SETTLED_IDS := 100

var settings: Dictionary = {"master": 0.8, "music": 0.6, "sfx": 0.8}
## Banked rewards (spendable gold, lifetime XP). Levels come in Milestone 4.
var bank: Dictionary = {"xp": 0, "gold": 0}
var stats: Dictionary = {"expeditions": 0, "victories": 0, "extractions": 0, "defeats": 0}
## Newest first.
var history: Array[Dictionary] = []
var settled_run_ids: Array[String] = []
## Reserved for Milestone 4 (resume an expedition); always null for now.
var active_run: Variant = null


func to_dict() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "profile": {"settings": settings}, "character": {"bank": bank, "stats": stats},
		"history": history, "settled_run_ids": settled_run_ids, "active_run": active_run}


## Builds SaveData from parsed JSON. Returns null and fills `errors` when invalid.
static func from_dict(data: Variant, errors: PackedStringArray) -> SaveData:
	if not data is Dictionary:
		errors.append("save is not a JSON object")
		return null
	var dict: Dictionary = data
	var version: Variant = dict.get("schema_version")
	if not (version is float or version is int) or int(version) != SCHEMA_VERSION:
		errors.append("unsupported schema_version %s" % [version])
		return null
	var result := SaveData.new()
	var profile: Variant = dict.get("profile", {})
	var settings_in: Variant = profile.get("settings", {}) if profile is Dictionary else null
	if settings_in is Dictionary:
		for key: String in result.settings:
			var v: Variant = settings_in.get(key, result.settings[key])
			if (v is float or v is int) and float(v) >= 0.0 and float(v) <= 1.0:
				result.settings[key] = float(v)
			else:
				errors.append("settings.%s out of range" % key)
	var character: Variant = dict.get("character", {})
	if not character is Dictionary:
		errors.append("character section missing")
		return null
	for section: String in ["bank", "stats"]:
		var target: Dictionary = result.bank if section == "bank" else result.stats
		var source: Variant = character.get(section, {})
		if not source is Dictionary:
			errors.append("character.%s is not an object" % section)
			return null
		for key: String in target:
			var v: Variant = source.get(key, 0)
			if not (v is float or v is int) or int(v) < 0:
				errors.append("character.%s.%s invalid" % [section, key])
				return null
			target[key] = int(v)
	var history_in: Variant = dict.get("history", [])
	if history_in is Array:
		for entry: Variant in history_in:
			if entry is Dictionary:
				result.history.append(entry)
	var ids: Variant = dict.get("settled_run_ids", [])
	if ids is Array:
		for id: Variant in ids:
			result.settled_run_ids.append(str(id))
	return result
