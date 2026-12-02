extends Node
## Global audio service (autoload "Audio"). Master / Music / SFX buses with saved
## volumes, procedurally generated sounds, and a music loop.
## Large fights stay listenable: every sound has a voice limit (extra plays are
## dropped, never stacked), a minimum retrigger interval and random pitch variation.
## Browser note: web audio only starts after the first click or key press (browser
## autoplay rules); Godot resumes the audio context automatically on that input.

const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
## volume_db, max simultaneous voices, min seconds between plays, pitch variation.
const MIX := {
	&"bolt": [-17.0, 3, 0.05, 0.08], &"burst": [-5.0, 2, 0.1, 0.05], &"hit": [-19.0, 4, 0.03, 0.15],
	&"enemy_death": [-14.0, 4, 0.04, 0.12], &"player_hurt": [-5.0, 1, 0.12, 0.05], &"dash": [-11.0, 2, 0.05, 0.06],
	&"xp": [-21.0, 3, 0.035, 0.12], &"upgrade": [-8.0, 1, 0.2, 0.0], &"telegraph": [-17.0, 2, 0.25, 0.04],
	&"boss_charge": [-6.0, 1, 0.3, 0.0], &"boss_volley": [-9.0, 1, 0.3, 0.0], &"boss_slam": [-4.0, 1, 0.3, 0.0],
	&"boss_summon": [-8.0, 1, 0.3, 0.0], &"boss_roar": [-3.0, 1, 0.5, 0.0], &"treasure": [-8.0, 1, 0.3, 0.0],
	&"victory": [-6.0, 1, 0.5, 0.0], &"defeat": [-6.0, 1, 0.5, 0.0], &"click": [-15.0, 2, 0.04, 0.05],
	&"coin": [-11.0, 2, 0.08, 0.05], &"heal": [-10.0, 1, 0.2, 0.0],
}
## Music rendering budget per frame (keeps building the loop from causing hitches).
const MUSIC_BUDGET_USEC := 3000
const MUSIC_DB := -9.0

var _streams: Dictionary[StringName, AudioStream] = {}
var _pools: Dictionary[StringName, Array] = {}
var _last_played: Dictionary[StringName, int] = {}
var _music: AudioStreamPlayer
var _music_builder: MusicBuilder
var _music_wanted: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	for key in SfxSynth.KEYS:
		_streams[key] = SfxSynth.build(key)
		var pool: Array[AudioStreamPlayer] = []
		for i in int(MIX[key][1]):
			var player := AudioStreamPlayer.new()
			player.stream = _streams[key]
			player.bus = &"SFX"
			add_child(player)
			pool.append(player)
		_pools[key] = pool
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_music_builder = MusicBuilder.new()


## Stop everything on shutdown so no playback is still referenced by the audio server.
func _exit_tree() -> void:
	for pool: Array in _pools.values():
		for player: AudioStreamPlayer in pool:
			player.stop()
	_music.stop()


static func ensure_buses() -> void:
	for bus in [&"Music", &"SFX"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


func _process(_delta: float) -> void:
	if _music_builder != null and not _music_builder.is_done():
		var start := Time.get_ticks_usec()
		while not _music_builder.is_done() and Time.get_ticks_usec() - start < MUSIC_BUDGET_USEC:
			_music_builder.step(512)
		if _music_builder.is_done():
			_music.stream = _music_builder.stream()
			if _music_wanted:
				_music.play()


## Plays a sound unless its voice limit or retrigger interval says otherwise.
## Returns true if it played.
## Silences every sound effect and forgets retrigger times (music keeps playing).
func stop_all_sfx() -> void:
	for pool: Array in _pools.values():
		for player: AudioStreamPlayer in pool:
			player.stop()
	_last_played.clear()


func play(key: StringName, pitch: float = 1.0) -> bool:
	if not _pools.has(key):
		return false
	var mix_row: Array = MIX[key]
	var now := Time.get_ticks_msec()
	if now - _last_played.get(key, -100000) < int(float(mix_row[2]) * 1000.0):
		return false
	for player: AudioStreamPlayer in _pools[key]:
		if not player.playing:
			var variation: float = mix_row[3]
			player.pitch_scale = pitch * (1.0 + _rng.randf_range(-variation, variation))
			player.volume_db = mix_row[0]
			player.play()
			_last_played[key] = now
			return true
	return false  # every voice busy: drop instead of stacking volume


func active_voices(key: StringName) -> int:
	var count := 0
	for player: AudioStreamPlayer in _pools.get(key, []):
		if player.playing:
			count += 1
	return count


func voice_limit(key: StringName) -> int:
	return int(MIX[key][1]) if MIX.has(key) else 0


func has_sound(key: StringName) -> bool:
	return _streams.has(key) and _streams[key] != null


func set_music_enabled(enabled: bool) -> void:
	_music_wanted = enabled
	if enabled and _music.stream != null and not _music.playing:
		_music.play()
	elif not enabled:
		_music.stop()


func is_music_ready() -> bool:
	return _music_builder != null and _music_builder.is_done()


## Linear 0..1 volume for a bus (0 mutes).
func set_volume(bus: StringName, linear: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, linear <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.0001)))


func get_volume(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	if index == -1 or AudioServer.is_bus_mute(index):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))


func apply_settings(settings: Dictionary) -> void:
	set_volume(&"Master", settings.get("master", 0.8))
	set_volume(&"Music", settings.get("music", 0.6))
	set_volume(&"SFX", settings.get("sfx", 0.8))
