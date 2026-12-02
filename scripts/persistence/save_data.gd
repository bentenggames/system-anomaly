class_name SaveData
extends RefCounted
## Plain, versioned save contents, serialised as one JSON envelope:
##   schema_version
##   profile        settings (across characters)
##   character      the permanent adventurer (CharacterState): level, XP, gold, talent,
##                  items, equipped weapon, statistics
##   history        the last expeditions, newest first
##   settled_run_ids, last_settled_run_id   settlement is applied once per run id
##   active_run     the expedition in progress at its last checkpoint, or null
## Character and run settlement are in one file so they always commit together.
## Schema 1 (Milestone 3: banked XP and gold only) is migrated when loaded.

const SCHEMA_VERSION := 2
const MAX_HISTORY := 30
const MAX_SETTLED_IDS := 100
const DEFAULT_CONFIG := "res://data/character/character_config.tres"

var settings: Dictionary = {"master": 0.8, "music": 0.6, "sfx": 0.8}
var character: CharacterState
## Newest first.
var history: Array[Dictionary] = []
var settled_run_ids: Array[String] = []
var last_settled_run_id: String = ""
## RunSerializer output for the expedition in progress, or null. Checked for shape
## here; ids and indices are checked when the run is restored.
var active_run: Variant = null
## Schema the data was converted from (0 = loaded as the current schema).
var migrated_from: int = 0
## Things the player should be told about this load (e.g. a dropped stale run).
var notes: PackedStringArray = []


## A new save with a newly created level-1 character.
func _init(config: CharacterConfig = null) -> void:
	character = CharacterState.create(config if config != null else load(DEFAULT_CONFIG) as CharacterConfig)


func to_dict() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "profile": {"settings": settings}, "character": character.to_dict(),
		"history": history, "settled_run_ids": settled_run_ids, "last_settled_run_id": last_settled_run_id,
		"active_run": active_run}


## Builds SaveData from parsed JSON (schema 1 or 2). Returns null and fills `errors`
## when invalid. Nothing is guessed: a bad value rejects the whole save.
static func from_dict(data: Variant, errors: PackedStringArray, config: CharacterConfig = null) -> SaveData:
	if config == null:
		config = load(DEFAULT_CONFIG) as CharacterConfig
	if not data is Dictionary:
		errors.append("save is not a JSON object")
		return null
	var dict: Dictionary = data
	var version: Variant = dict.get("schema_version")
	if not CharacterState._is_whole(version):
		errors.append("schema_version missing")
		return null
	if int(version) > SCHEMA_VERSION:
		errors.append("the save was written by a newer version of the game (schema %d; this version reads up to %d)" % [int(version), SCHEMA_VERSION])
		return null
	if int(version) < 1:
		errors.append("unsupported schema_version %s" % [version])
		return null
	var result := SaveData.new(config)
	var profile: Variant = dict.get("profile", {})
	var settings_in: Variant = profile.get("settings", {}) if profile is Dictionary else null
	if settings_in is Dictionary:
		for key: String in result.settings:
			var v: Variant = settings_in.get(key, result.settings[key])
			if (v is float or v is int) and float(v) >= 0.0 and float(v) <= 1.0:
				result.settings[key] = float(v)
			else:
				errors.append("settings.%s out of range" % key)
	if int(version) == 1:
		if not _migrate_v1(dict, result, config, errors):
			return null
	else:
		var character := CharacterState.from_dict(dict.get("character"), errors)
		if character == null:
			return null
		character.apply_level_ups(config)  # in case the level curve was lowered since
		result.character = character
	var history_in: Variant = dict.get("history", [])
	if history_in is Array:
		for entry: Variant in history_in:
			if entry is Dictionary:
				result.history.append(entry)
	var ids: Variant = dict.get("settled_run_ids", [])
	if ids is Array:
		for id: Variant in ids:
			result.settled_run_ids.append(str(id))
	var last_id: Variant = dict.get("last_settled_run_id", "")
	result.last_settled_run_id = last_id if last_id is String else ""
	var active: Variant = dict.get("active_run")
	if active != null and not active is Dictionary:
		errors.append("active_run is not an object")
		return null
	if active is Dictionary and str(active.get("run_id", "")) in result.settled_run_ids:
		# Already banked; it must never be resumed or settled again.
		result.notes.append("A finished expedition was still marked as in progress; it was already settled and has been closed.")
		active = null
	result.active_run = active
	return result


## Schema 1 had banked XP and gold but no levels. Banked XP becomes character XP
## (levels are worked out with the current curve), banked gold becomes spendable gold.
static func _migrate_v1(dict: Dictionary, result: SaveData, config: CharacterConfig, errors: PackedStringArray) -> bool:
	var character_in: Variant = dict.get("character", {})
	if not character_in is Dictionary:
		errors.append("character section missing")
		return false
	var values := {}
	for section: String in ["bank", "stats"]:
		var source: Variant = character_in.get(section, {})
		if not source is Dictionary:
			errors.append("character.%s is not an object" % section)
			return false
		var keys: Array = ["xp", "gold"] if section == "bank" else CharacterState.STAT_KEYS
		for key: String in keys:
			var v: Variant = source.get(key, 0)
			if not CharacterState._is_whole(v) or int(v) < 0:
				errors.append("character.%s.%s invalid" % [section, key])
				return false
			values["%s.%s" % [section, key]] = int(v)
	var character := CharacterState.create(config)
	character.add_xp(values["bank.xp"], config)
	character.gold = values["bank.gold"]
	for key in CharacterState.STAT_KEYS:
		character.stats[key] = values["stats." + key]
	result.character = character
	result.migrated_from = 1
	return true
