class_name GameFlow
extends Node
## Prototype game flow: READY -> PLAYING <-> PAUSED -> RESULT -> restart.
## Owns pausing and screen transitions. Restart frees the whole encounter and builds
## a fresh one, so no state can leak between attempts.
## Later milestones grow this into the town / map / settlement flow controller.

enum Screen { READY, PLAYING, PAUSED, RESULT }

const CONTROLS_TEXT := "WASD / Arrows — move      Space — dash (brief invulnerability)\nQ — Arcane Burst at the mouse cursor      Esc / P — pause"
const ACCENT := Color("8e6cff")
const VICTORY_COLOR := Color("7be07b")
const DEFEAT_COLOR := Color("ff5a5a")

@export var encounter_scene: PackedScene

@onready var encounter_host: Node2D = $EncounterHost
@onready var hud: Hud = $Hud
@onready var overlay: MenuOverlay = $Overlay

var encounter: Encounter
var screen: Screen = Screen.READY
## Number of encounters built this session (restart count + 1).
var encounters_started: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	encounter_host.process_mode = Node.PROCESS_MODE_PAUSABLE
	overlay.primary_pressed.connect(_on_primary_pressed)
	overlay.secondary_pressed.connect(_on_secondary_pressed)
	overlay.set_footer(build_label())
	start_encounter()
	_set_screen(Screen.PLAYING if "--autostart" in OS.get_cmdline_user_args() else Screen.READY)


## Replaces the current encounter with a brand-new instance.
func start_encounter() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
	encounter = encounter_scene.instantiate() as Encounter
	encounter_host.add_child(encounter)
	encounter.finished.connect(_on_encounter_finished)
	# Debug/soak-test flag; only settable from the command line, never in normal play.
	if "--invulnerable" in OS.get_cmdline_user_args():
		encounter.player.debug_invulnerable = true
	hud.bind(encounter)
	encounters_started += 1


func restart() -> void:
	start_encounter()
	_set_screen(Screen.PLAYING)


func begin() -> void:
	if screen == Screen.READY:
		_set_screen(Screen.PLAYING)


func set_paused(paused: bool) -> void:
	if paused and screen == Screen.PLAYING:
		_set_screen(Screen.PAUSED)
	elif not paused and screen == Screen.PAUSED:
		_set_screen(Screen.PLAYING)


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


func _on_encounter_finished(_result: Encounter.Result) -> void:
	_set_screen(Screen.RESULT)


func _set_screen(new_screen: Screen) -> void:
	screen = new_screen
	get_tree().paused = screen != Screen.PLAYING
	match screen:
		Screen.READY:
			overlay.show_screen("SYSTEM ANOMALY", "Combat Prototype — %s" % encounter.data.display_name,
				"Survive for %d seconds. Your Magic Bolt fires automatically at the nearest enemy.\n\n%s" % [roundi(encounter.data.duration), CONTROLS_TEXT],
				"Start", "", "Click or press any key to begin", ACCENT)
		Screen.PLAYING:
			overlay.hide_overlay()
		Screen.PAUSED:
			overlay.show_screen("PAUSED", "", CONTROLS_TEXT, "Resume", "Restart", "Esc / P to resume   ·   R to restart", ACCENT)
		Screen.RESULT:
			_show_result()


func _show_result() -> void:
	var won := encounter.result == Encounter.Result.VICTORY
	var survived := Hud.format_time(floorf(encounter.elapsed))
	var subtitle := "You survived the %s." % encounter.data.display_name if won else "You fell after %s." % survived
	var body := "Time survived   %s\nEnemies slain   %d\nXP collected   %d" % [survived, encounter.kills, encounter.xp]
	overlay.show_screen("VICTORY" if won else "DEFEATED", subtitle, body, "Restart", "", "Press R to restart",
		VICTORY_COLOR if won else DEFEAT_COLOR)


## Version plus optional CI build stamp (res://build_info.txt is written by CI, not committed).
static func build_label() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var info := "local build"
	if FileAccess.file_exists("res://build_info.txt"):
		info = FileAccess.get_file_as_string("res://build_info.txt").strip_edges()
	return "v%s · %s" % [version, info]
