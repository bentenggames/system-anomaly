class_name RoomPanels
extends RefCounted
## Builds the choice panels shown outside combat: map rooms (treasure, mystery,
## merchant, rest, train, exit), their results, the settlement summary, and the
## resume prompt for a saved expedition. Each option carries the action it runs;
## the actions call back into GameFlow, which owns state changes and saving.
## Split out of GameFlow so the flow controller stays about transitions.

const GOLD_COLOR := Color("ffcf4a")
const VICTORY_COLOR := Color("7be07b")
const DEFEAT_COLOR := Color("ff5a5a")
const EXIT_COLOR := Color("3fe0d0")
const REST_COLOR := Color("59b8ff")
const MERCHANT_COLOR := Color("6be08a")

var flow: GameFlow


func _init(p_flow: GameFlow) -> void:
	flow = p_flow


## Returns {title, subtitle, body, accent, options: [{label, enabled, action}]}.
func build(mode: StringName, body_override: String = "") -> Dictionary:
	var run := flow.run
	var panel := {"title": "", "subtitle": "", "body": body_override, "accent": GameFlow.ACCENT, "options": []}
	if run != null:
		panel["subtitle"] = "HP %d / %d   ·   Gold %d" % [ceili(run.current_health()), roundi(run.max_health()), run.gold]
	match mode:
		&"treasure":
			_treasure(panel)
		&"event":
			_event(panel)
		&"merchant":
			_merchant(panel)
		&"rest":
			_rest(panel)
		&"train":
			_train(panel)
		&"extraction":
			panel["title"] = "EXIT TUNNEL"
			panel["accent"] = EXIT_COLOR
			panel["body"] = "Daylight above. Leave now and bank 100%% of your XP (%d, talent included) and gold (%d), or press on toward the Goblin King.\nIf you die, you keep only 25%% of your XP and none of the gold." % [run.earned_xp(), run.gold]
			_add(panel, "Leave the dungeon with everything", true, func() -> void: flow.end_run(RunState.Outcome.EXTRACTED))
			_add(panel, "Press on", true, func() -> void:
				flow.finish_room()
				flow.go_to_map())
		&"result":
			panel["title"] = run.current().type_name().to_upper()
			_add(panel, "Continue", true, flow.go_to_map)
		&"settlement":
			_settlement(panel)
		&"resume":
			_resume(panel)
		&"lost_run":
			_lost_run(panel)
	return panel


func _add(panel: Dictionary, label: String, enabled: bool, action: Callable) -> void:
	panel["options"].append({"label": label, "enabled": enabled, "action": action})


func _treasure(panel: Dictionary) -> void:
	var run := flow.run
	panel["title"] = "TREASURE"
	panel["accent"] = GOLD_COLOR
	panel["body"] = "A goblin strongbox, half buried in the rubble."
	_add(panel, "Open the chest", true, func() -> void:
		var found := RunRules.open_treasure(run)
		Sfx.play(&"treasure")
		flow.finish_room()
		var upgrade: UpgradeData = found["upgrade"]
		flow.show_node(&"result", "+%d gold%s" % [found["gold"], "\nInside: %s — %s" % [upgrade.display_name, upgrade.description] if upgrade != null else ""]))


func _event(panel: Dictionary) -> void:
	var run := flow.run
	var event := flow.current_event
	panel["title"] = event.title.to_upper()
	panel["body"] = event.text
	for option in event.options:
		var label := option.label + (" (%d gold)" % option.gold_cost if option.gold_cost > 0 else "") + ("  —  " + option.hint if option.hint != "" else "")
		_add(panel, label, RunRules.can_pick_option(run, option), func() -> void:
			var text := RunRules.resolve_event(run, option)
			flow.finish_room()
			flow.show_node(&"result", text))


func _merchant(panel: Dictionary) -> void:
	var run := flow.run
	panel["title"] = "MERCHANT"
	panel["accent"] = MERCHANT_COLOR
	var body := "\"Shiny things for shiny coins, adventurer.\"\n"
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
		_add(panel, label, not item["sold"] and run.gold >= int(item["price"]) and not maxed, func() -> void:
			if RunRules.buy(run, i):
				Sfx.play(&"heal" if upgrade == null else &"coin")
				flow.checkpoint()  # a purchase is final, even if the game closes now
			flow.show_node(&"merchant"))
	panel["body"] = body
	_add(panel, "Leave", true, func() -> void:
		flow.finish_room()
		flow.go_to_map())


func _rest(panel: Dictionary) -> void:
	var run := flow.run
	panel["title"] = "REST STOP"
	panel["accent"] = REST_COLOR
	panel["body"] = "A quiet alcove with a dying campfire. You have time for one thing."
	var heal := minf(run.max_health() * run.expedition.rest_heal_fraction, run.max_health() - run.current_health())
	_add(panel, "Rest: heal %d%% (+%d health)" % [roundi(run.expedition.rest_heal_fraction * 100.0), ceili(heal)], true, func() -> void:
		var healed := RunRules.rest(run)
		Sfx.play(&"heal")
		flow.finish_room()
		flow.show_node(&"result", "You rest by the fire. +%d health." % roundi(healed)))
	var trainable := RunRules.train_options(run)
	_add(panel, "Train: improve one of your upgrades" if not trainable.is_empty() else "Train: learn a random new upgrade", true, func() -> void:
		if trainable.is_empty():
			var gained := RunRules.train(run, null)
			Sfx.play(&"upgrade")
			flow.finish_room()
			flow.show_node(&"result", "You practise a new technique: %s." % ("%s\n%s" % [gained.display_name, gained.description] if gained != null else "nothing new"))
		else:
			flow.show_node(&"train"))


func _train(panel: Dictionary) -> void:
	var run := flow.run
	panel["title"] = "TRAIN"
	panel["accent"] = REST_COLOR
	var body := "Choose an upgrade to improve by one level. Each level adds:\n"
	for upgrade in RunRules.train_options(run).slice(0, 5):
		body += "\n%s: %s" % [upgrade.display_name, upgrade.description]
		_add(panel, "%s  (level %d → %d)" % [upgrade.display_name, run.stacks_of(upgrade.id), run.stacks_of(upgrade.id) + 1], true, func() -> void:
			RunRules.train(run, upgrade)
			Sfx.play(&"upgrade")
			flow.finish_room()
			flow.show_node(&"result", "%s improved to level %d.\nEach level: %s" % [upgrade.display_name, run.stacks_of(upgrade.id), upgrade.description]))
	panel["body"] = body


func _settlement(panel: Dictionary) -> void:
	var run := flow.run
	var s := flow.last_summary
	match run.outcome:
		RunState.Outcome.VICTORY:
			panel["title"] = "EXPEDITION COMPLETE"
			panel["accent"] = VICTORY_COLOR
			panel["subtitle"] = "The Goblin King has fallen."
		RunState.Outcome.EXTRACTED:
			panel["title"] = "EXTRACTED"
			panel["accent"] = EXIT_COLOR
			panel["subtitle"] = "You escaped with everything you carried."
		_:
			panel["title"] = "DEFEATED"
			panel["accent"] = DEFEAT_COLOR
			panel["subtitle"] = "You fell on floor %d. You keep 25%% of your XP and none of the gold." % run.floor_number()
	var lines: PackedStringArray = []
	lines.append("Fights won %d   ·   Enemies slain %d   ·   Time %s" % [run.fights_won, run.kills, Hud.format_time(run.time)])
	lines.append("XP %d + talent %d = %d  →  banked %d   ·   Gold %d  →  banked %d" % [
		s.get("xp_collected", run.xp), s.get("xp_talent", 0), s.get("xp_earned", run.earned_xp()), s.get("xp_banked", 0),
		s.get("gold_earned", run.gold), s.get("gold_banked", 0)])
	lines.append(level_line(flow.save.character, flow.character_config, int(s.get("level_before", flow.save.character.level))))
	lines.append("Upgrades (left behind): %s" % run.upgrade_summary())
	if flow.save_message != "":
		lines.append("\n" + flow.save_message)
	panel["body"] = "\n".join(lines)
	if not flow.last_write_ok:
		_add(panel, "Retry saving", true, func() -> void:
			flow.retry_settlement_save()
			flow.show_node(&"settlement"))
	_add(panel, "Return to town", true, flow.return_to_town)


## "LEVEL UP! ..." when levels were gained since `level_before`, else progress to the next level.
static func level_line(character: CharacterState, config: CharacterConfig, level_before: int) -> String:
	var progress := "Level %d   ·   %d / %d XP to level %d" % [character.level, character.xp, config.xp_for_next_level(character.level), character.level + 1]
	if character.level <= level_before:
		return progress
	var gained := character.level - level_before
	return "LEVEL UP!  %d → %d:  +%d max health, +%d Magic Bolt damage\n%s" % [level_before, character.level,
		roundi(config.max_health_per_level * gained), roundi(config.auto_damage_per_level * gained), progress]


func _resume(panel: Dictionary) -> void:
	var run := flow.run
	panel["title"] = "EXPEDITION IN PROGRESS"
	panel["subtitle"] = "%s  ·  rank %s  ·  %s" % [run.expedition.display_name, run.expedition.rank, panel["subtitle"]]
	var where := ""
	match run.phase:
		RunState.Phase.MAP:
			where = "On the map, choosing floor %d of %d." % [mini(run.visited.size() + 1, run.floor_count()), run.floor_count()]
		RunState.Phase.FIGHT:
			where = "At the start of %s (floor %d). The fight starts again from the beginning." % [run.current_encounter().display_name, run.floor_number()]
		RunState.Phase.REWARD:
			where = "After winning a fight on floor %d: your upgrade choice is waiting." % run.floor_number()
		RunState.Phase.ROOM:
			where = "In the %s on floor %d." % [run.current().type_name().to_lower(), run.floor_number()]
	panel["body"] = "%s\nXP %d   ·   Upgrades: %s\n\n%s" % [where, run.xp, run.upgrade_summary(), GameFlow.CHECKPOINT_TEXT]
	_add(panel, "Resume the expedition", true, flow.resume_run)
	_add(panel, "Abandon it (counts as a defeat: keep 25% of the XP, no gold)", true, func() -> void: flow.end_run(RunState.Outcome.DEFEAT))


func _lost_run(panel: Dictionary) -> void:
	panel["title"] = "EXPEDITION LOST"
	panel["accent"] = DEFEAT_COLOR
	panel["subtitle"] = ""
	panel["body"] = "Your saved expedition could not be restored:\n%s\n\nIt will be closed like an abandoned expedition: you keep 25%% of the XP it had collected and none of its gold. Your character, gold and items are safe." % flow.restore_error
	_add(panel, "Close it and return to town", true, flow.close_lost_run)
