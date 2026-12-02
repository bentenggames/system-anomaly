class_name SaveSession
extends RefCounted
## The loaded save and its file for one game session: loading (backup fallback and
## schema 1 migration), writing, and the "damaged save" state.
## A damaged save with no valid backup blocks every write until the player chooses
## "start a fresh save" (which keeps the damaged file); it is never silently replaced.

var service: SaveService
var config: CharacterConfig
var data: SaveData
## True when the save on disk is damaged and was not replaced yet.
var blocked: bool = false
## Shown to the player in town (errors, migrations, failed writes).
var message: String = ""
## False for debug sessions started from the command line: nothing is read or written.
var persist: bool = true


func _init(path: String, p_config: CharacterConfig, legacy_path: String = "", p_persist: bool = true) -> void:
	config = p_config
	persist = p_persist
	service = SaveService.new(path, config, legacy_path)


## Loads the save. A brand new character (or a migrated schema 1 save) is written
## straight away, so it exists on disk before the first expedition.
func load() -> void:
	if not persist:
		data = SaveData.new(config)
		return
	data = service.load_save()
	message = service.last_error if service.last_error != "" else service.notice
	blocked = data == null
	if data == null:
		data = SaveData.new(config)  # play on, but never overwrite the damaged file
		return
	if not data.notes.is_empty():
		message = "\n".join(data.notes) if message == "" else message + "\n" + "\n".join(data.notes)
	if service.created_new or data.migrated_from > 0 or not data.notes.is_empty():
		write()


## Writes the whole save. False (and a readable message) if blocked or the write failed.
func write() -> bool:
	if not persist:
		return true
	if blocked:
		return false
	if service.write(data) != OK:
		message = "Saving failed: %s. Your progress is kept while the game is open; it will be saved again at the next checkpoint." % service.last_error
		return false
	if message.begins_with("Saving failed"):
		message = ""
	return true


## The player chose to replace a damaged save. The damaged files are kept with a
## .corrupt extension for inspection instead of being deleted.
func start_fresh() -> void:
	var path := service.path
	var dir := DirAccess.open(path.get_base_dir())
	if dir != null:
		for file_path in [path, service.backup_path()]:
			if FileAccess.file_exists(file_path):
				dir.rename(file_path, file_path + ".corrupt")
	blocked = false  # `data` is what was played since loading (a new character)
	message = "Started a fresh save. The damaged file was kept with a .corrupt extension."
	write()
