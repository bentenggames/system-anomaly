extends TestSuite
## Audio manager: sounds, buses, volume settings, voice limits and music.


func _audio() -> Node:
	return tree.root.get_node_or_null(^"Audio")


func test_every_sound_is_generated() -> void:
	var audio := _audio()
	if not check(audio != null, "Audio autoload present"):
		return
	for key in SfxSynth.KEYS:
		check(audio.has_sound(key), "%s exists" % key)
		check(SfxSynth.samples(key).size() > 100, "%s has samples" % key)


func test_buses_and_volume_settings() -> void:
	var audio := _audio()
	for bus in [&"Master", &"Music", &"SFX"]:
		check(AudioServer.get_bus_index(bus) != -1, "%s bus exists" % bus)
	audio.set_volume(&"Music", 0.5)
	check_near(audio.get_volume(&"Music"), 0.5, 0.01, "music volume set")
	audio.set_volume(&"SFX", 0.0)
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX")), "0 mutes the bus")
	audio.apply_settings({"master": 0.8, "music": 0.6, "sfx": 0.8})
	check_near(audio.get_volume(&"SFX"), 0.8, 0.01, "settings applied")


func test_settings_slider_changes_volume_and_saves() -> void:
	var main := FlowDriver.make_main(self)
	await physics_frames(1)
	main.town.show_tab("settings")
	(main.town.sliders["sfx"] as HSlider).value = 0.3
	check_near(_audio().get_volume(&"SFX"), 0.3, 0.01, "slider changes the bus")
	check_near(SaveService.new(main.save_path).load_save().settings["sfx"], 0.3, 0.001, "setting saved")
	_audio().apply_settings({"master": 0.8, "music": 0.6, "sfx": 0.8})


func test_retrigger_interval_and_voice_limit() -> void:
	var audio := _audio()
	audio.stop_all_sfx()  # earlier suites may have just played these sounds
	check(audio.play(&"boss_slam"), "first play")
	check(not audio.play(&"boss_slam"), "immediate retrigger is dropped")
	var played := 0
	for i in 12:
		if audio.play(&"burst"):
			played += 1
		OS.delay_msec(105)  # just past the 0.1 s retrigger interval
	check(audio.active_voices(&"burst") <= audio.voice_limit(&"burst"), "never more voices than the limit")
	check(played < 12, "plays are dropped while every voice is busy (%d/12)" % played)


func test_music_loop_builds() -> void:
	var builder := MusicBuilder.new()
	check(not builder.is_done(), "not built yet")
	builder.step(10000000)
	check(builder.is_done(), "finished")
	var stream := builder.stream()
	check_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "loops")
	check(stream.data.size() > MusicBuilder.RATE * 2 * 10, "at least 10 s of music")
