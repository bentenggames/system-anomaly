class_name GameFlow
extends Node
## Game flow controller:
##   TOWN -> MAP -> (fight: PLAYING <-> PAUSED -> REWARD | room: NODE) -> MAP -> ... -> boss
##   -> SETTLEMENT -> TOWN.   Dying, extracting or beating the boss ends the expedition;
## Settlement banks rewards exactly once and the save is written.
## Owns the RunState (temporary) and the SaveData (persistent). Each fight is a brand
## new Encounter instance, so nothing leaks between fights or expeditions.

enum Screen { TOWN, MAP, PLAYING, PAUSED, REWARD, NODE, SETTLEMENT }

const ACCENT := Color("8e6cff")
const VICTORY_COLOR := Color("7be07b")
const DEFEAT_COLOR := Color("ff5a5a")
const GOLD_COLOR := Color("ffcf4a")
const CONTROLS_TEXT := "WASD / Arrows — move      Space — dash (brief invulnerability)\nQ — Arcane Burst at the mouse cursor      Esc / P — pause"

@export var dungeons: Array[ExpeditionData] = []
@export var encounter_scene: PackedScene
## Tests point this at a scratch file so they never touch the player's save.
@export var save_path: String = SaveService.DEFAULT_PATH

@onready var encounter_host: Node2D = $EncounterHost
@onready var hud: Hud = $Hud
@onready var overlay: MenuOverlay = $Overlay
@onready var reward_overlay: RewardOverlay = $RewardOverlay
@onready var town: TownScreen = $Town
@onready var map_screen: MapScreen = $MapScreen
@onready var choice_panel: ChoicePanel = $ChoicePanel

var save_service: SaveService
var save: SaveData
## True when the save on disk is damaged and was not replaced yet.
var save_blocked: bool = false
var save_message: String = ""
var run: RunState
var encounter: Encounter
var screen: Screen = Screen.TOWN
var encounters_started: int = 0
## Summary of the last settled expedition (shown on the settlement screen).
var last_summary: Dictionary = {}
## What the NODE panel is showing: treasure, event, event_result, merchant, rest,
## train, extraction, result, settlement.
var node_mode: StringName = &""
var _node_actions: Array[Callable] = []
var _damage_this_fight: float = 0.0
var _last_gold: int = 0
var _event: MysteryEventData


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	encounter_host.process_mode = Node.PROCESS_MODE_PAUSABLE
	overlay.primary_pressed.connect(func() -> void: set_paused(false))
	overlay.secondary_pressed.connect(abandon_run)
	reward_overlay.chosen.connect(choose_upgrade)
	choice_panel.option_chosen.connect(choose_option)
	map_screen.node_chosen.connect(func(id: int) -> void: select_node(id))
	town.enter_dungeon_requested.connect(func(index: int) -> void: enter_dungeon(index))
	town.settings_changed.connect(_on_settings_changed)
	town.new_save_requested.connect(_start_fresh_save)
	overlay.set_footer(build_label())
	_load_save()
	var args := OS.get_cmdline_user_args()
	if "--autostart" in args or Array(args).any(func(a: String) -> bool: return a.begins_with("--room=")):
		enter_dungeon(0)
		var room := 0
		for arg in args:
			if arg.begins_with("--room="):
				room = int(arg.trim_prefix("--room="))
		if room > 0:
			debug_fight(room)
		else:
			select_node(run.available_nodes()[0])
	else:
		_set_screen(Screen.TOWN)


# --- Save ---------------------------------------------------------------------

func _load_save() -> void:
	save_service = SaveService.new(save_path)
	save = save_service.load_save()
	save_message = save_service.last_error
	save_blocked = save == null
	if save == null:
		save = SaveData.new()  # play on, but never overwrite the damaged file silently
	_audio_apply()


func _write_save() -> bool:
	if save_blocked:
		return false
	if save_service.write(save) != OK:
		save_message = "Saving failed: %s. Your progress is kept in memory; try again from town." % save_service.last_error
		return false
	return true


func _start_fresh_save() -> void:
	# Keep the damaged files for inspection instead of deleting them.
	var dir := DirAccess.open(save_path.get_base_dir())
	if dir != null:
		for path in [save_path, save_service.backup_path()]:
			if FileAccess.file_exists(path):
				dir.rename(path, path + ".corrupt")
	save_blocked = false
	save_message = "Started a fresh save. The damaged file was kept with a .corrupt extension."
	_write_save()
	_set_screen(Screen.TOWN)


func _on_settings_changed(settings: Dictionary) -> void:
	save.settings = settings
	_audio_apply()
	_write_save()


func _audio_apply() -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio != null:
		audio.apply_settings(save.settings)
		audio.set_music_enabled(true)


# --- Expedition ---------------------------------------------------------------

## Starts a new expedition in dungeon `index` (seed 0 = random).
func enter_dungeon(index: int = 0, run_seed: int = 0) -> void:
	run = RunState.new(dungeons[clampi(index, 0, dungeons.size() - 1)], run_seed if run_seed != 0 else randi())
	Sfx.play(&"click")
	_set_screen(Screen.MAP)


## Moves to a map node if it is a legal choice and opens it. Returns false otherwise.
func select_node(id: int) -> bool:
	if screen != Screen.MAP or run == null or not run.select(id):
		return false
	Sfx.play(&"click")
	match run.current().type:
		MapNode.Type.COMBAT, MapNode.Type.ELITE, MapNode.Type.BOSS:
			_start_fight()
		MapNode.Type.TREASURE:
			_show_node(&"treasure")
		MapNode.Type.EVENT:
			_event = RunRules.event_for(run)
			_show_node(&"event")
		MapNode.Type.MERCHANT:
			_show_node(&"merchant")
		MapNode.Type.REST:
			_show_node(&"rest")
		MapNode.Type.EXTRACTION:
			_show_node(&"extraction")
	return true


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
	# Debug/soak-test flag; only settable from the command line, never in normal play.
	if "--invulnerable" in OS.get_cmdline_user_args():
		encounter.player.debug_invulnerable = true
	hud.bind(encounter, run)
	encounters_started += 1
	_set_screen(Screen.PLAYING)


func _on_encounter_finished(result: Encounter.Result) -> void:
	run.record_fight(encounter, _damage_this_fight)
	if result == Encounter.Result.DEFEAT:
		_end_run(RunState.Outcome.DEFEAT)
		return
	_last_gold = RunRules.fight_gold(run)
	run.gold += _last_gold
	if run.is_boss_node():
		_end_run(RunState.Outcome.VICTORY)
		return
	run.heal_after_fight()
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
	_set_screen(Screen.MAP)


func abandon_run() -> void:
	if run != null and screen == Screen.PAUSED:
		_end_run(RunState.Outcome.DEFEAT)


func _end_run(outcome: RunState.Outcome) -> void:
	run.outcome = outcome
	last_summary = Settlement.settle(save, run)
	_write_save()
	Sfx.play(&"defeat" if outcome == RunState.Outcome.DEFEAT else &"victory")
	_show_node(&"settlement")


func return_to_town() -> void:
	if encounter != null:
		encounter_host.remove_child(encounter)
		encounter.queue_free()
		encounter = null
	run = null
	_set_screen(Screen.TOWN)


# --- Rooms outside combat -------------------------------------------------------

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


func _show_node(mode: StringName, body_override: String = "") -> void:
	node_mode = mode
	var options: Array[Dictionary] = []
	_node_actions = []
	var title := ""
	var subtitle := "HP %d / %d   ·   Gold %d" % [ceili(run.current_health()), roundi(run.max_health()), run.gold]
	var body := body_override
	var accent := ACCENT
	match mode:
		&"treasure":
			title = "TREASURE"
			accent = GOLD_COLOR
			body = "A goblin strongbox, half buried in the rubble."
			_add_option(options, "Open the chest", true, func() -> void:
				var found := RunRules.open_treasure(run)
				Sfx.play(&"treasure")
				var upgrade: UpgradeData = found["upgrade"]
				_show_node(&"result", "+%d gold%s" % [found["gold"], "\nInside: %s — %s" % [upgrade.display_name, upgrade.description] if upgrade != null else ""]))
		&"event":
			title = _event.title.to_upper()
			body = _event.text
			for option in _event.options:
				var label := option.label + (" (%d gold)" % option.gold_cost if option.gold_cost > 0 else "") + ("  —  " + option.hint if option.hint != "" else "")
				_add_option(options, label, RunRules.can_pick_option(run, option), func() -> void:
					_show_node(&"result", RunRules.resolve_event(run, option)))
		&"merchant":
			title = "MERCHANT"
			accent = Color("6be08a")
			body = "\"Shiny things for shiny coins, adventurer.\"\n"
			var stock := RunRules.merchant_stock(run)
			for i in stock.size():
				var item: Dictionary = stock[i]
				var upgrade: UpgradeData = item["upgrade"]
				var label: String
				if upgrade != null and not item["sold"]:
					var level := run.stacks_of(upgrade.id)
					body += "\n%s%s: %s" % [upgrade.display_name, " (level %d → %d)" % [level, level + 1] if level > 0 else "", upgrade.description]
				if upgrade != null:
					label = "%s (%s) — %d gold%s" % [upgrade.display_name, UpgradeData.rarity_name(upgrade.rarity), item["price"], "  [sold]" if item["sold"] else ""]
				else:
					label = "Healing draught: +%d%% health — %d gold%s" % [roundi(float(item["heal_fraction"]) * 100.0), item["price"], "  [sold]" if item["sold"] else ""]
				var maxed := upgrade != null and run.stacks_of(upgrade.id) >= upgrade.max_stacks
				_add_option(options, label, not item["sold"] and run.gold >= int(item["price"]) and not maxed, func() -> void:
					if RunRules.buy(run, i):
						Sfx.play(&"heal" if upgrade == null else &"coin")
					_show_node(&"merchant"))
			_add_option(options, "Leave", true, func() -> void: _set_screen(Screen.MAP))
		&"rest":
			title = "REST STOP"
			accent = Color("59b8ff")
			body = "A quiet alcove with a dying campfire. You have time for one thing."
			var heal := minf(run.max_health() * run.expedition.rest_heal_fraction, run.max_health() - run.current_health())
			_add_option(options, "Rest: heal %d%% (+%d health)" % [roundi(run.expedition.rest_heal_fraction * 100.0), ceili(heal)], true, func() -> void:
				var healed := RunRules.rest(run)
				Sfx.play(&"heal")
				_show_node(&"result", "You rest by the fire. +%d health." % roundi(healed)))
			var trainable := RunRules.train_options(run)
			_add_option(options, "Train: improve one of your upgrades" if not trainable.is_empty() else "Train: learn a random new upgrade", true, func() -> void:
				if trainable.is_empty():
					var gained := RunRules.train(run, null)
					Sfx.play(&"upgrade")
					_show_node(&"result", "You practise a new technique: %s." % ("%s\n%s" % [gained.display_name, gained.description] if gained != null else "nothing new"))
				else:
					_show_node(&"train"))
		&"train":
			title = "TRAIN"
			accent = Color("59b8ff")
			body = "Choose an upgrade to improve by one level. Each level adds:\n"
			for upgrade in RunRules.train_options(run).slice(0, 5):
				body += "\n%s: %s" % [upgrade.display_name, upgrade.description]
				_add_option(options, "%s  (level %d → %d)" % [upgrade.display_name, run.stacks_of(upgrade.id), run.stacks_of(upgrade.id) + 1], true, func() -> void:
					RunRules.train(run, upgrade)
					Sfx.play(&"upgrade")
					_show_node(&"result", "%s improved to level %d.\nEach level: %s" % [upgrade.display_name, run.stacks_of(upgrade.id), upgrade.description]))
		&"extraction":
			title = "EXIT TUNNEL"
			accent = Color("3fe0d0")
			body = "Daylight above. Leave now and bank 100%% of your XP (%d) and gold (%d), or press on toward the Goblin King.\nIf you die, you keep only 25%% of your XP and none of the gold." % [run.xp, run.gold]
			_add_option(options, "Leave the dungeon with everything", true, func() -> void: _end_run(RunState.Outcome.EXTRACTED))
			_add_option(options, "Press on", true, func() -> void: _set_screen(Screen.MAP))
		&"result":
			title = run.current().type_name().to_upper()
			_add_option(options, "Continue", true, func() -> void: _set_screen(Screen.MAP))
		&"settlement":
			var s := last_summary
			match run.outcome:
				RunState.Outcome.VICTORY:
					title = "EXPEDITION COMPLETE"
					accent = VICTORY_COLOR
					subtitle = "The Goblin King has fallen."
				RunState.Outcome.EXTRACTED:
					title = "EXTRACTED"
					accent = Color("3fe0d0")
					subtitle = "You escaped with everything you carried."
				_:
					title = "DEFEATED"
					accent = DEFEAT_COLOR
					subtitle = "You fell on floor %d. You keep 25%% of your XP and none of the gold." % run.floor_number()
			body = "Fights won %d   ·   Enemies slain %d   ·   Time %s\nXP %d → banked %d   ·   Gold %d → banked %d\nUpgrades (left behind): %s" % [
				run.fights_won, run.kills, Hud.format_time(run.time), s.get("xp_earned", run.xp), s.get("xp_banked", 0),
				s.get("gold_earned", run.gold), s.get("gold_banked", 0), run.upgrade_summary()]
			if save_message != "":
				body += "\n\n" + save_message
			_add_option(options, "Return to town", true, return_to_town)
	choice_panel.show_panel(title, subtitle, body, options, accent)
	_set_screen(Screen.SETTLEMENT if mode == &"settlement" else Screen.NODE)


func _add_option(options: Array[Dictionary], label: String, enabled: bool, action: Callable) -> void:
	options.append({"label": label, "enabled": enabled})
	_node_actions.append(action)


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
	get_tree().paused = screen != Screen.PLAYING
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
			town.show_town(save, dungeons, save_message)
		Screen.MAP:
			if encounter != null:
				encounter_host.remove_child(encounter)
				encounter.queue_free()
				encounter = null
			map_screen.show_map(run)
		Screen.PAUSED:
			overlay.show_screen("PAUSED", "Floor %d / %d — %s" % [run.floor_number(), run.floor_count(), run.current_encounter().display_name],
				"%s\n\nUpgrades: %s" % [CONTROLS_TEXT, run.upgrade_summary()],
				"Resume", "Abandon expedition", "Esc / P to resume   ·   abandoning counts as a defeat", ACCENT)
		Screen.REWARD:
			reward_overlay.show_offer(run, run.max_health(), _last_gold)


## Version plus optional CI build stamp (res://build_info.txt is written by CI, not committed).
static func build_label() -> String:
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	var info := "local build"
	if FileAccess.file_exists("res://build_info.txt"):
		info = FileAccess.get_file_as_string("res://build_info.txt").strip_edges()
	return "v%s · %s" % [version, info]
