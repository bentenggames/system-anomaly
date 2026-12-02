class_name GameFlow
extends Node
## Expedition flow controller:
##   READY -> room (PLAYING <-> PAUSED) -> REWARD (pick 1 of 3 upgrades) -> next room
##   -> ... -> boss room -> RESULT.  Dying in any room -> RESULT.  R restarts the run.
## Owns the RunState (temporary expedition state). Each room is a brand-new Encounter
## instance, so nothing leaks between rooms or attempts.

enum Screen { READY, PLAYING, PAUSED, REWARD, RESULT }

const CONTROLS_TEXT := "WASD / Arrows — move      Space — dash (brief invulnerability)\nQ — Arcane Burst at the mouse cursor      Esc / P — pause"
const ACCENT := Color("8e6cff")
const VICTORY_COLOR := Color("7be07b")
const DEFEAT_COLOR := Color("ff5a5a")

@export var expedition: ExpeditionData
@export var encounter_scene: PackedScene

@onready var encounter_host: Node2D = $EncounterHost
@onready var hud: Hud = $Hud
@onready var overlay: MenuOverlay = $Overlay
@onready var reward_overlay: RewardOverlay = $RewardOverlay

var run: RunState
var encounter: Encounter
var screen: Screen = Screen.READY
## Rooms built this session (for tests and debugging).
var encounters_started: int = 0
## Outcome of the whole run (NONE while it is in progress).
var run_result: Encounter.Result = Encounter.Result.NONE


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	encounter_host.process_mode = Node.PROCESS_MODE_PAUSABLE
	overlay.primary_pressed.connect(_on_primary_pressed)
	overlay.secondary_pressed.connect(_on_secondary_pressed)
	reward_overlay.chosen.connect(choose_upgrade)
	overlay.set_footer(build_label())
	start_run()
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--room="):  # debug: jump to a room, e.g. --room=5 for the boss
			jump_to_room(int(arg.trim_prefix("--room=")) - 1)
	_set_screen(Screen.PLAYING if "--autostart" in args else Screen.READY)


## Starts a fresh expedition at room 1 (seed 0 = random).
func start_run(run_seed: int = 0) -> void:
	run = RunState.new(expedition, run_seed if run_seed != 0 else randi())
	run_result = Encounter.Result.NONE
	_start_room()


## Debug/testing helper: continue the current run from another room.
func jump_to_room(index: int) -> void:
	run.room_index = clampi(index, 0, run.room_count() - 1)
	run.pending_offer = []
	_start_room()


func restart() -> void:
	start_run()
	_set_screen(Screen.PLAYING)


func begin() -> void:
	if screen == Screen.READY:
		_set_screen(Screen.PLAYING)


func set_paused(paused: bool) -> void:
	if paused and screen == Screen.PLAYING:
		_set_screen(Screen.PAUSED)
	elif not paused and screen == Screen.PAUSED:
		_set_screen(Screen.PLAYING)


## Takes upgrade `index` from the current offer and starts the next room.
func choose_upgrade(index: int) -> void:
	if screen != Screen.REWARD:
		return
	var offer := run.get_offer()
	if index < 0 or index >= offer.size():
		return
	run.choose(offer[index])
	_start_room()
	_set_screen(Screen.PLAYING)


func _start_room() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
	encounter = encounter_scene.instantiate() as Encounter
	encounter.data = run.current_encounter()
	encounter.run_state = run
	encounter_host.add_child(encounter)
	encounter.finished.connect(_on_encounter_finished)
	# Debug/soak-test flag; only settable from the command line, never in normal play.
	if "--invulnerable" in OS.get_cmdline_user_args():
		encounter.player.debug_invulnerable = true
	hud.bind(encounter, run)
	encounters_started += 1


func _on_encounter_finished(result: Encounter.Result) -> void:
	run.record_room(encounter)
	if result == Encounter.Result.DEFEAT:
		run_result = Encounter.Result.DEFEAT
		_set_screen(Screen.RESULT)
		return
	run.heal_after_clear(encounter.player.health.max_health)
	if run.is_last_room():
		run_result = Encounter.Result.VICTORY
		_set_screen(Screen.RESULT)
	else:
		_set_screen(Screen.REWARD)


func _unhandled_input(event: InputEvent) -> void:
	match screen:
		Screen.READY:
			if _is_press(event):
				get_viewport().set_input_as_handled()
				begin()
		Screen.PLAYING:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				set_paused(true)
		Screen.PAUSED:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				set_paused(false)
			elif event.is_action_pressed(&"restart"):
				get_viewport().set_input_as_handled()
				restart()
		Screen.REWARD:
			for i in 3:
				if event.is_action_pressed(StringName("choose_%d" % (i + 1))):
					get_viewport().set_input_as_handled()
					choose_upgrade(i)
					return
		Screen.RESULT:
			if event.is_action_pressed(&"restart"):
				get_viewport().set_input_as_handled()
				restart()


func _notification(what: int) -> void:
	# Auto-pause when the window/tab loses focus (important in the browser).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if screen == Screen.PLAYING:
			set_paused(true)


func _is_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo
	if event is InputEventMouseButton:
		return event.pressed
	return false


func _on_primary_pressed() -> void:
	match screen:
		Screen.READY:
			begin()
		Screen.PAUSED:
			set_paused(false)
		Screen.RESULT:
			restart()


func _on_secondary_pressed() -> void:
	if screen == Screen.PAUSED:
		restart()


func _set_screen(new_screen: Screen) -> void:
	screen = new_screen
	get_tree().paused = screen != Screen.PLAYING
	reward_overlay.visible = screen == Screen.REWARD
	match screen:
		Screen.READY:
			overlay.show_screen("SYSTEM ANOMALY", "%s — %d rooms, then the Goblin King" % [expedition.display_name, run.room_count() - 1],
				"Survive each room, then choose 1 of 3 upgrades. Upgrades stack until the expedition ends.\nYour Magic Bolt fires automatically at the nearest enemy.\n\n%s" % CONTROLS_TEXT,
				"Start", "", "Click or press any key to begin", ACCENT)
		Screen.PLAYING:
			overlay.hide_overlay()
		Screen.PAUSED:
			overlay.show_screen("PAUSED", _room_label(), "%s\n\nUpgrades: %s" % [CONTROLS_TEXT, _upgrade_summary()],
				"Resume", "Restart run", "Esc / P to resume   ·   R to restart the run", ACCENT)
		Screen.REWARD:
			overlay.hide_overlay()
			reward_overlay.show_offer(run, encounter.player.health.max_health)
		Screen.RESULT:
			_show_result()


func _show_result() -> void:
	var won := run_result == Encounter.Result.VICTORY
	var subtitle := "The Goblin King has fallen." if won else "You fell in %s." % _room_label()
	var body := "Time   %s\nRooms cleared   %d / %d\nEnemies slain   %d\nXP collected   %d\n\nUpgrades: %s" % [
		Hud.format_time(floorf(run.time)), run.rooms_cleared, run.room_count(), run.kills, run.xp, _upgrade_summary()]
	overlay.show_screen("EXPEDITION COMPLETE" if won else "DEFEATED", subtitle, body, "New run", "", "Press R to start a new run",
		VICTORY_COLOR if won else DEFEAT_COLOR)


func _room_label() -> String:
	return "room %d/%d: %s" % [run.room_index + 1, run.room_count(), run.current_encounter().display_name]


func _upgrade_summary() -> String:
	var parts: PackedStringArray = []
	for entry in run.owned():
		var upgrade: UpgradeData = entry["upgrade"]
		parts.append("%s ×%d" % [upgrade.display_name, entry["stacks"]] if entry["stacks"] > 1 else upgrade.display_name)
	return ", ".join(parts) if not parts.is_empty() else "none yet"


## Version plus optional CI build stamp (res://build_info.txt is written by CI, not committed).
static func build_label() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var info := "local build"
	if FileAccess.file_exists("res://build_info.txt"):
		info = FileAccess.get_file_as_string("res://build_info.txt").strip_edges()
	return "v%s · %s" % [version, info]
