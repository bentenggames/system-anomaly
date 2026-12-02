extends TestSuite
## Save file: versioned JSON, temp-file writes, backup, corruption handling.


func _service() -> SaveService:
	var path := "user://test_save_service_%d.json" % randi()
	track_file(path)
	return SaveService.new(path)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_round_trip() -> void:
	var service := _service()
	var data := SaveData.new()
	data.character.gold = 123
	data.character.add_xp(456, load(SaveData.DEFAULT_CONFIG))
	data.settings["music"] = 0.25
	data.history.append({"result": "victory"})
	data.settled_run_ids.append("run-1")
	check_eq(service.write(data), OK, "write succeeds")
	var loaded := service.load_save()
	check(loaded != null, "loads")
	check_eq([loaded.character.gold, loaded.character.total_xp, loaded.character.level], [123, 456, 4], "character restored (456 XP = level 4)")
	check_near(loaded.settings["music"], 0.25, 0.0001, "settings restored")
	check_eq(loaded.settled_run_ids, ["run-1"] as Array[String], "settled ids restored")
	check(not FileAccess.file_exists(service.temp_path()), "temp file renamed into place")


func test_missing_save_starts_fresh() -> void:
	var loaded := _service().load_save()
	check(loaded != null and loaded.character.gold == 0 and loaded.character.level == 1, "fresh level-1 character when no save exists")


func test_corrupt_save_falls_back_to_backup() -> void:
	var service := _service()
	var data := SaveData.new()
	data.character.gold = 10
	service.write(data)
	data.character.gold = 20
	service.write(data)  # the first save becomes the backup
	check(FileAccess.file_exists(service.backup_path()), "backup kept")
	_write_text(service.path, "{ not json")
	var loaded := service.load_save()
	check(loaded != null and service.used_backup, "backup used")
	check_eq(loaded.character.gold, 10, "previous good save restored")
	check(service.last_error != "", "the player is told")


func test_corrupt_save_without_backup_is_reported_not_overwritten() -> void:
	var service := _service()
	_write_text(service.path, "garbage")
	var loaded := service.load_save()
	check(loaded == null, "no silent defaults")
	check(service.last_error.contains("damaged"), "readable error: %s" % service.last_error)
	check_eq(FileAccess.get_file_as_string(service.path), "garbage", "damaged file left untouched")


func test_invalid_values_and_versions_are_rejected() -> void:
	var errors := PackedStringArray()
	check(SaveData.from_dict({"schema_version": 999}, errors) == null, "unknown schema version rejected")
	errors.clear()
	var bad := SaveData.new().to_dict()
	bad["character"]["gold"] = -5
	check(SaveData.from_dict(bad, errors) == null, "negative gold rejected")
	check(not errors.is_empty(), "with a reason")


func test_game_with_damaged_save_blocks_overwrites_until_player_decides() -> void:
	var path := "user://test_damaged_%d.json" % randi()
	_write_text(path, "{broken")
	var main := FlowDriver.make_main(self, path)
	await physics_frames(1)
	check(main.save_blocked, "writing is blocked")
	check(main.save_message.contains("damaged"), "message shown in town")
	check(not main.write_save(), "no write while blocked")
	check_eq(FileAccess.get_file_as_string(path), "{broken", "damaged save untouched")
	main.start_fresh_save()
	check(not main.save_blocked, "player chose a fresh save")
	check(FileAccess.file_exists(path + ".corrupt"), "damaged file kept as .corrupt")
	check(SaveService.new(path).load_save() != null, "new valid save written")
