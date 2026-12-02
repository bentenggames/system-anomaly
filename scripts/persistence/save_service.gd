class_name SaveService
extends RefCounted
## Reads and writes the save envelope under user://.
## Writes go to a temp file first, then replace the save; the previous good save is
## kept as a backup. A corrupt save falls back to the backup; if both are bad the
## error is reported and nothing is overwritten until the player saves again
## (so a corrupt file is never silently replaced with defaults on load).
##
## Schema 2 uses its own file name. The schema 1 file (Milestone 3) is only read, once,
## to migrate it, and is never modified, so an older build sharing the same browser
## storage (the stable site) keeps working with its own file.

const DEFAULT_PATH := "user://system_anomaly_save_v2.json"
## Milestone 3 (schema 1) save, migrated when no schema 2 save exists yet.
const LEGACY_PATH := "user://system_anomaly_save.json"

var path: String
## Older save to migrate from when `path` does not exist ("" = none).
var legacy_path: String
var config: CharacterConfig
var last_error: String = ""
## Information for the player that is not an error (e.g. a migrated save).
var notice: String = ""
## True when the last load had to use the backup.
var used_backup: bool = false
## True when the last load found no save at all and created a new character.
var created_new: bool = false


func _init(p_path: String = DEFAULT_PATH, p_config: CharacterConfig = null, p_legacy_path: String = "") -> void:
	path = p_path
	legacy_path = p_legacy_path
	config = p_config if p_config != null else load(SaveData.DEFAULT_CONFIG) as CharacterConfig


func backup_path() -> String:
	return path + ".bak"


func temp_path() -> String:
	return path + ".tmp"


## Loads the save. Missing save -> fresh SaveData. Corrupt -> backup, else null with
## last_error set (callers keep playing on fresh data but must not overwrite blindly).
func load_save() -> SaveData:
	last_error = ""
	notice = ""
	used_backup = false
	created_new = false
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(backup_path()):
		if legacy_path != "" and FileAccess.file_exists(legacy_path):
			var legacy_errors := PackedStringArray()
			var legacy := _read(legacy_path, legacy_errors)
			if legacy != null:
				notice = "Your earlier progress was carried over: %d banked XP became level %d, and %d gold is ready to spend." % [
					legacy.character.total_xp, legacy.character.level, legacy.character.gold]
				return legacy
			notice = "An older save was found but could not be read (%s). It was left untouched; a new character was created." % ", ".join(legacy_errors)
		created_new = true
		return SaveData.new(config)
	var errors := PackedStringArray()
	var data := _read(path, errors)
	if data != null:
		return data
	var backup_errors := PackedStringArray()
	var backup := _read(backup_path(), backup_errors)
	if backup != null:
		used_backup = true
		last_error = "Save file was damaged (%s); restored the backup." % ", ".join(errors)
		return backup
	errors.append_array(backup_errors)
	last_error = "Save file is damaged and no valid backup exists: %s" % ", ".join(errors)
	return null


func _read(file_path: String, errors: PackedStringArray) -> SaveData:
	if not FileAccess.file_exists(file_path):
		errors.append("%s missing" % file_path.get_file())
		return null
	var text := FileAccess.get_file_as_string(file_path)
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s: %s" % [file_path.get_file(), json.get_error_message()])
		return null
	return SaveData.from_dict(json.data, errors, config)


## Writes atomically-ish: temp file, then backup the old save, then rename into place.
func write(data: SaveData) -> Error:
	last_error = ""
	var file := FileAccess.open(temp_path(), FileAccess.WRITE)
	if file == null:
		last_error = "Could not write %s (%s)" % [temp_path(), error_string(FileAccess.get_open_error())]
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data.to_dict(), "\t", true, true))
	file.close()
	var dir := DirAccess.open(path.get_base_dir())
	if dir == null:
		last_error = "Could not open save folder"
		return ERR_CANT_OPEN
	if FileAccess.file_exists(path):
		# Keep the previous save only if it is itself valid.
		var check := PackedStringArray()
		if _read(path, check) != null:
			dir.copy(path, backup_path())
	var err := dir.rename(temp_path(), path)
	if err != OK:
		last_error = "Could not replace the save (%s)" % error_string(err)
	return err
