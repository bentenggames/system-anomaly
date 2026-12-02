class_name GameFlow
extends Node
## Game flow controller:
##   TOWN -> MAP -> (fight: PLAYING <-> PAUSED -> REWARD | room: NODE) -> MAP -> ... -> boss
##   -> SETTLEMENT -> TOWN.
## Dying, extracting or beating the boss ends the expedition. Settlement banks the
## rewards into the permanent character exactly once, in the same save write that
## clears the active run. Every safe checkpoint (expedition start, room entry, fight
## won, reward chosen, room resolved, merchant purchase) is saved, so closing the game
## resumes there; a fight that was interrupted restarts from its beginning.
## Owns the RunState (temporary) and the SaveSession (persistent). Each fight is a
## brand new Encounter instance, so nothing leaks between fights or expeditions.
## Room panels are built by RoomPanels; town purchases go through TownShop.

enum Screen { TOWN, MAP, PLAYING, PAUSED, REWARD, NODE, SETTLEMENT }

const ACCENT := Color("8e6cff")
const CONTROLS_TEXT := "WASD / Arrows — move      Space — dash (brief invulnerability)\nQ — Arcane Burst at the mouse cursor      Esc / P — pause"
const CHECKPOINT_TEXT := "Your expedition is saved at the start of every room. If the game closes during a fight, that fight restarts from its beginning and nothing collected in the unfinished attempt is kept. Reward choices are never rerolled."

@export var dungeons: Array[ExpeditionData] = []
@export var character_config: CharacterConfig
@export var encounter_scene: PackedScene
## Tests point this at a scratch file so they never touch the player's save.
@export var save_path: String = SaveService.DEFAULT_PATH
## Older (schema 1) save to migrate when `save_path` does not exist. Empty = the
## Milestone 3 file, but only for the default save path (never for test saves).
@export var legacy_save_path: String = ""

@onready var encounter_host: Node2D = $EncounterHost
@onready var hud: Hud = $Hud
@onready var overlay: MenuOverlay = $Overlay
@onready var reward_overlay: RewardOverlay = $RewardOverlay
@onready var town: TownScreen = $Town
@onready var map_screen: MapScreen = $MapScreen
@onready var choice_panel: ChoicePanel = $ChoicePanel
@onready var dev_console: DevConsole = $DevConsole

var session: SaveSession
var save: SaveData:
	get:
		return session.data if session != null else null
## True when the save on disk is damaged and was not replaced yet.
var save_blocked: bool:
	get:
		return session != null and session.blocked
var save_message: String:
	get:
		return session.message if session != null else ""
## False after a save write failed (the settlement screen then offers a retry).
var last_write_ok: bool = true
var run: RunState
var encounter: Encounter
var screen: Screen = Screen.TOWN
var encounters_started: int = 0
## Summary of the last settled expedition (shown on the settlement screen).
var last_summary: Dictionary = {}
## What the NODE panel is showing: treasure, event, merchant, rest, train, extraction,
## result, settlement, resume, lost_run.
var node_mode: StringName = &""
var panels: RoomPanels
## The mystery event in the current room (deterministic per room).
var current_event: MysteryEventData
## A saved expedition that failed validation, and why (closed from the lost_run panel).
var lost_run: Dictionary = {}
var restore_error: String = ""
## Developer console (` or F2; dev builds only) and its god-mode switch.
var dev_commands: DevCommands
var dev_invulnerable: bool = false
var _node_actions: Array[Callable] = []
var _damage_this_fight: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	encounter_host.process_mode = Node.PROCESS_MODE_PAUSABLE
	panels = RoomPanels.new(self)
	overlay.primary_pressed.connect(func() -> void: set_paused(false))
	overlay.secondary_pressed.connect(abandon_run)
	reward_overlay.chosen.connect(choose_upgrade)
	choice_panel.option_chosen.connect(choose_option)
	map_screen.node_chosen.connect(func(id: int) -> void: select_node(id))
	town.enter_dungeon_requested.connect(func(index: int) -> void: enter_dungeon(index))
	town.settings_changed.connect(_on_settings_changed)
	town.new_save_requested.connect(start_fresh_save)
	town.buy_requested.connect(func(id: StringName) -> void: buy_item(id))
	town.equip_requested.connect(func(id: StringName) -> void: equip_item(id))
	overlay.set_footer(build_label())
	dev_commands = DevCommands.new(self)
	dev_console.enabled = DevCommands.is_dev_build(build_stamp())
	dev_console.command_submitted.connect(_on_dev_command)
	dev_console.opened.connect(func() -> void: get_tree().paused = true)
	dev_console.closed.connect(func() -> void: get_tree().paused = screen != Screen.PLAYING)
	var args := OS.get_cmdline_user_args()
	var debug_start := "--autostart" in args or Array(args).any(func(a: String) -> bool: return a.begins_with("--room="))
	# Debug sessions never read or write the player's save.
	_load_save(not debug_start)
	if debug_start:
		enter_dungeon(0)
		var room := 0
		for arg in args:
			if arg.begins_with("--room="):
				room = int(arg.trim_prefix("--room="))
		if room > 0:
			debug_fight(room)
		else:
			select_node(run.available_nodes()[0])
	elif run != null:
		show_node(&"resume")
	elif not lost_run.is_empty():
		show_node(&"lost_run")
	else:
		_set_screen(Screen.TOWN)


# --- Save ---------------------------------------------------------------------

func _load_save(persist: bool = true) -> void:
	var legacy := legacy_save_path
	if legacy == "" and save_path == SaveService.DEFAULT_PATH:
		legacy = SaveService.LEGACY_PATH
	session = SaveSession.new(save_path, character_config, legacy, persist)
	session.load()
	_audio_apply()
	if save.active_run != null:
		var errors := PackedStringArray()
		run = RunSerializer.from_dict(save.active_run, dungeons, character_config, errors)
		if run == null:
			lost_run = save.active_run
			restore_error = "; ".join(errors)
			print("Save: the saved expedition could not be restored: %s" % restore_error)
		else:
			print("Save: expedition restored at checkpoint %s, floor %d" % [RunState.Phase.keys()[run.phase], run.floor_number()])


func write_save() -> bool:
	last_write_ok = session.write()
	return last_write_ok


## Saves the expedition at its current safe checkpoint (plus the character).
func checkpoint() -> void:
	if run != null and run.outcome == RunState.Outcome.IN_PROGRESS:
		save.active_run = RunSerializer.to_dict(run)
	write_save()


func start_fresh_save() -> void:
	session.start_fresh()
	_set_screen(Screen.TOWN)


func _on_settings_changed(settings: Dictionary) -> void:
	save.settings = settings
	_audio_apply()
	write_save()


func _audio_apply() -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio != null:
		audio.apply_settings(save.settings)
		audio.set_music_enabled(true)


# --- Town -----------------------------------------------------------------------

## Buys a town shop item with banked gold and saves. False if not possible.
func buy_item(id: StringName) -> bool:
	if screen != Screen.TOWN or save_blocked or not TownShop.buy(save.character, character_config.item(id)):
		return false
	Sfx.play(&"coin")
	write_save()
	_set_screen(Screen.TOWN)
	return true


## Puts an owned weapon in the weapon slot and saves. False if not possible.
func equip_item(id: StringName) -> bool:
	if screen != Screen.TOWN or save_blocked or not TownShop.equip(save.character, character_config.item(id)):
		return false
	Sfx.play(&"click")
	write_save()
	_set_screen(Screen.TOWN)
	return true


# --- Expedition ---------------------------------------------------------------

## Starts a new expedition in dungeon `index` (seed 0 = random) with the character's
## current loadout. Refused while another expedition is still in progress.
func enter_dungeon(index: int = 0, run_seed: int = 0) -> void:
	if run != null and run.outcome == RunState.Outcome.IN_PROGRESS:
		return
	var dungeon := dungeons[clampi(index, 0, dungeons.size() - 1)]
	run = RunState.new(dungeon, run_seed if run_seed != 0 else randi(), null, save.character.loadout(character_config))
	Sfx.play(&"click")
	checkpoint()  # the generated map
	_set_screen(Screen.MAP)


## Moves to a map node if it is a legal choice and opens it. Returns false otherwise.
func select_node(id: int) -> bool:
	if screen != Screen.MAP or run == null or not run.select(id):
		return false
	Sfx.play(&"click")
	checkpoint()  # room entry: a fight restarts from here if the game closes
	_open_current_node()
	return true


func _open_current_node() -> void:
	match run.current().type:
		MapNode.Type.COMBAT, MapNode.Type.ELITE, MapNode.Type.BOSS:
			_start_fight()
		MapNode.Type.TREASURE:
			show_node(&"treasure")
		MapNode.Type.EVENT:
			current_event = RunRules.event_for(run)
			show_node(&"event")
		MapNode.Type.MERCHANT:
			show_node(&"merchant")
		MapNode.Type.REST:
			show_node(&"rest")
		MapNode.Type.EXTRACTION:
			show_node(&"extraction")


## Continues a restored expedition from its saved checkpoint.
func resume_run() -> void:
	match run.phase:
		RunState.Phase.MAP:
			go_to_map()
		RunState.Phase.FIGHT:
			_start_fight()
		RunState.Phase.REWARD:
			_set_screen(Screen.REWARD)
		RunState.Phase.ROOM:
			_open_current_node()


## Debug/testing: fight room `room` immediately (1-based combat pool index; one past
## the pool is the boss). Bypasses map rules on purpose.
func debug_fight(room: int) -> void:
	var dungeon := run.expedition
	if room > dungeon.combat_pool.size():
		run.current_node = run.map.boss_id()
	else:
		var start := run.map.start_nodes()[0]
		run.map.node(start).encounter = dungeon.combat_pool[room - 1]
		run.current_node = start
	run.visited.append(run.current_node)
	run.phase = RunState.Phase.FIGHT
	_start_fight()


func _start_fight() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
	encounter = encounter_scene.instantiate() as Encounter
	encounter.data = run.current_encounter()
	encounter.run_state = run
	encounter.seed_override = run.current().node_seed
	encounter_host.add_child(encounter)
	encounter.finished.connect(_on_encounter_finished)
	_damage_this_fight = 0.0
	encounter.player.damaged.connect(func(amount: float) -> void: _damage_this_fight += amount)
	# Debug flags: --invulnerable on the command line, or /god in the dev console.
	if dev_invulnerable or "--invulnerable" in OS.get_cmdline_user_args():
		encounter.player.debug_invulnerable = true
	hud.bind(encounter, run)
	encounters_started += 1
	_set_screen(Screen.PLAYING)


func _on_encounter_finished(result: Encounter.Result) -> void:
	run.record_fight(encounter, _damage_this_fight)
	if result == Encounter.Result.DEFEAT:
		end_run(RunState.Outcome.DEFEAT)
		return
	run.last_fight_gold = RunRules.fight_gold(run)
	run.gold += run.last_fight_gold
	if run.is_boss_node():
		end_run(RunState.Outcome.VICTORY)
		return
	run.heal_after_fight()
	run.phase = RunState.Phase.REWARD
	run.get_offer()  # rolled now, so the checkpoint holds the exact offer
	checkpoint()
	_set_screen(Screen.REWARD)


## Takes upgrade `index` from the post-fight offer and returns to the map.
func choose_upgrade(index: int) -> void:
	if screen != Screen.REWARD:
		return
	var offer := run.get_offer()
	if index < 0 or index >= offer.size():
		return
	run.choose(offer[index])
	Sfx.play(&"upgrade")
	finish_room()
	go_to_map()


## The current room is resolved: the next checkpoint is the map.
func finish_room() -> void:
	run.complete_node()
	checkpoint()


func go_to_map() -> void:
	_set_screen(Screen.MAP)


func abandon_run() -> void:
	if run != null and screen == Screen.PAUSED:
		end_run(RunState.Outcome.DEFEAT)


## Ends the expedition: settlement banks rewards into the character and clears the
## active run, then one save write commits both.
func end_run(outcome: RunState.Outcome) -> void:
	if run.outcome != RunState.Outcome.IN_PROGRESS:
		return
	run.outcome = outcome
	last_summary = Settlement.settle(save, run, character_config)
	write_save()
	Sfx.play(&"defeat" if outcome == RunState.Outcome.DEFEAT else &"victory")
	show_node(&"settlement")


func retry_settlement_save() -> void:
	write_save()


func return_to_town() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
		encounter = null
	run = null
	_set_screen(Screen.TOWN)


## Closes a saved expedition that could not be restored (like abandoning it).
func close_lost_run() -> void:
	Settlement.settle_unrestorable(save, lost_run, restore_error, character_config)
	lost_run = {}
	write_save()
	_set_screen(Screen.TOWN)


# --- Developer console ------------------------------------------------------------

func _on_dev_command(text: String) -> void:
	var lines := dev_commands.execute(text)
	print("Dev console: %s -> %s" % [text, lines[0] if not lines.is_empty() else ""])
	if text.strip_edges().trim_prefix("/").to_lower() == "clear":
		dev_console.clear()
		return
	for line in lines:
		dev_console.print_line(line)


func close_dev_console() -> void:
	dev_console.close()


## Redraws the town or map after a console command changed what they show.
func refresh_screen() -> void:
	if screen == Screen.TOWN or screen == Screen.MAP:
		_set_screen(screen)


## Console /reset: a new level-1 character, no expedition, settings kept.
func dev_reset_save() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
		encounter = null
	run = null
	lost_run = {}
	var settings := save.settings
	session.data = SaveData.new(character_config)
	session.data.settings = settings
	write_save()
	_set_screen(Screen.TOWN)


# --- Panels outside combat -------------------------------------------------------

## Picks option `index` on the current NODE / SETTLEMENT panel.
func choose_option(index: int) -> void:
	if (screen != Screen.NODE and screen != Screen.SETTLEMENT) or index < 0 or index >= _node_actions.size():
		return
	if not choice_panel.is_option_enabled(index):
		return
	Sfx.play(&"click")
	_node_actions[index].call()


func node_option_labels() -> PackedStringArray:
	return choice_panel.option_labels()


## Shows a choice panel (`mode` is a RoomPanels mode).
func show_node(mode: StringName, body_override: String = "") -> void:
	node_mode = mode
	var panel := panels.build(mode, body_override)
	var options: Array[Dictionary] = []
	_node_actions = []
	for option: Dictionary in panel["options"]:
		options.append({"label": option["label"], "enabled": option["enabled"]})
		_node_actions.append(option["action"])
	choice_panel.show_panel(panel["title"], panel["subtitle"], panel["body"], options, panel["accent"])
	_set_screen(Screen.SETTLEMENT if mode == &"settlement" else Screen.NODE)


# --- Screens and input ------------------------------------------------------------

func set_paused(paused: bool) -> void:
	if paused and screen == Screen.PLAYING:
		_set_screen(Screen.PAUSED)
	elif not paused and screen == Screen.PAUSED:
		_set_screen(Screen.PLAYING)


func _unhandled_input(event: InputEvent) -> void:
	match screen:
		Screen.TOWN:
			if event.is_action_pressed(&"ui_accept") and not save_blocked:
				get_viewport().set_input_as_handled()
				enter_dungeon(0)
		Screen.MAP:
			var available := run.available_nodes()
			for i in mini(available.size(), 5):
				if event.is_action_pressed(StringName("choose_%d" % (i + 1))):
					get_viewport().set_input_as_handled()
					select_node(_sorted_by_x(available)[i])
					return
		Screen.PLAYING:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				set_paused(true)
		Screen.PAUSED:
			if event.is_action_pressed(&"pause"):
				get_viewport().set_input_as_handled()
				set_paused(false)
		Screen.REWARD:
			for i in 3:
				if event.is_action_pressed(StringName("choose_%d" % (i + 1))):
					get_viewport().set_input_as_handled()
					choose_upgrade(i)
					return
		Screen.NODE, Screen.SETTLEMENT:
			for i in 5:
				if event.is_action_pressed(StringName("choose_%d" % (i + 1))):
					get_viewport().set_input_as_handled()
					choose_option(i)
					return


func _sorted_by_x(ids: PackedInt32Array) -> Array[int]:
	var result: Array[int] = []
	for id in ids:
		result.append(id)
	result.sort_custom(func(a: int, b: int) -> bool: return run.map.node(a).x < run.map.node(b).x)
	return result


func _notification(what: int) -> void:
	# Auto-pause when the window/tab loses focus (important in the browser).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if screen == Screen.PLAYING:
			set_paused(true)


func _set_screen(new_screen: Screen) -> void:
	screen = new_screen
	get_tree().paused = screen != Screen.PLAYING or dev_console.is_open()
	var in_fight := screen in [Screen.PLAYING, Screen.PAUSED, Screen.REWARD]
	hud.visible = in_fight
	encounter_host.visible = in_fight or screen == Screen.SETTLEMENT and encounter != null
	town.visible = screen == Screen.TOWN
	map_screen.visible = screen == Screen.MAP
	reward_overlay.visible = screen == Screen.REWARD
	choice_panel.visible = screen == Screen.NODE or screen == Screen.SETTLEMENT
	if screen != Screen.PAUSED:
		overlay.hide_overlay()
	match screen:
		Screen.TOWN:
			town.set_save_blocked(save_blocked)
			town.show_town(save, dungeons, character_config, save_message)
		Screen.MAP:
			if encounter != null:
				encounter_host.remove_child(encounter)
				encounter.queue_free()
				encounter = null
			map_screen.show_map(run, save_message if not last_write_ok else "")
		Screen.PAUSED:
			overlay.show_screen("PAUSED", "Floor %d / %d — %s" % [run.floor_number(), run.floor_count(), run.current_encounter().display_name],
				"%s\n\nUpgrades: %s\n\n%s" % [CONTROLS_TEXT, run.upgrade_summary(), CHECKPOINT_TEXT],
				"Resume", "Abandon expedition", "Esc / P to resume   ·   abandoning counts as a defeat", ACCENT)
		Screen.REWARD:
			reward_overlay.show_offer(run, run.max_health(), run.last_fight_gold)


## Version plus optional CI build stamp (res://build_info.txt is written by CI, not committed).
static func build_label() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var info := build_stamp()
	return "v%s · %s" % [version, info if info != "" else "local build"]


## "<commit> · <branch> · <date>" from CI, or "" for a local build.
static func build_stamp() -> String:
	if FileAccess.file_exists("res://build_info.txt"):
		return FileAccess.get_file_as_string("res://build_info.txt").strip_edges()
	return ""
