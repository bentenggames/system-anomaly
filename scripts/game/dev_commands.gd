class_name DevCommands
extends RefCounted
## Developer console commands for playtesting (hidden behind ` or F2; dev builds only).
## Each command changes the game through GameFlow and the same rules the game uses,
## and saves like the game would, so saved expeditions stay valid. Not available in
## the stable (`main`) build. Type /help in the console for the list.

## [name, arguments, description]. Order = the order /help lists them.
const COMMANDS: Array = [
	["help", "", "List every command"],
	["status", "", "Show the character and the expedition in progress"],
	["gold", "<amount>", "Add banked gold (negative removes)"],
	["xp", "<amount>", "Bank XP into the character (levels up; applies from the next expedition)"],
	["level", "<n>", "Set the character level (applies from the next expedition)"],
	["items", "", "List shop items and their ids"],
	["item", "<id>", "Give a shop item for free (weapons are equipped)"],
	["start", "[seed]", "In town: start an expedition, optionally with a fixed map seed"],
	["floor", "<n>", "On the map: jump so the next room you choose is on floor n (7 = boss)"],
	["boss", "", "On the map: jump to the room before the Goblin King"],
	["win", "", "In a fight: win it now (closes the console)"],
	["die", "", "In a fight: lose it now (tests defeat settlement)"],
	["god", "", "Toggle invulnerability in fights"],
	["heal", "", "During an expedition: restore full health"],
	["rungold", "<amount>", "During an expedition: add carried (unbanked) gold"],
	["upgrades", "", "List expedition upgrades, their ids and your levels"],
	["upgrade", "<id> [levels]", "During an expedition: gain an upgrade (up to its max level)"],
	["reset", "confirm", "Delete the character and any expedition: a fresh level-1 save (settings kept)"],
	["clear", "", "Clear the console"],
]

var flow: GameFlow


func _init(p_flow: GameFlow) -> void:
	flow = p_flow


## True unless this is the stable build. CI writes "<commit> · <branch> · <date>" into
## res://build_info.txt; local builds have no stamp and count as dev builds.
static func is_dev_build(stamp: String) -> bool:
	var parts := stamp.split(" · ")
	return parts.size() < 2 or parts[1].strip_edges() != "main"


## Runs one console line and returns the lines to print.
func execute(line: String) -> PackedStringArray:
	var words := line.strip_edges().trim_prefix("/").split(" ", false)
	if words.is_empty():
		return PackedStringArray()
	var name := words[0].to_lower()
	var args := words.slice(1)
	var method := "_cmd_" + name
	if not has_method(method):
		return PackedStringArray(["Unknown command '/%s'. Type /help for the list." % name])
	var result: Variant = call(method, args)
	return PackedStringArray([result]) if result is String else result


func _cmd_help(_args: PackedStringArray) -> PackedStringArray:
	var lines := PackedStringArray(["Commands (the / is optional; ` or F2 closes the console, Up/Down recall earlier lines):"])
	for entry: Array in COMMANDS:
		var usage := ("/%s %s" % [entry[0], entry[1]]).strip_edges()
		lines.append("  %s  —  %s" % [usage, entry[2]])
	return lines


func _cmd_clear(_args: PackedStringArray) -> PackedStringArray:
	return PackedStringArray()  # the console clears itself


func _cmd_status(_args: PackedStringArray) -> PackedStringArray:
	var c := flow.save.character
	var cfg := flow.character_config
	var lines := PackedStringArray()
	lines.append("Character: level %d (%d / %d XP), %d gold, weapon %s, items %s" % [c.level, c.xp, cfg.xp_for_next_level(c.level),
		c.gold, c.weapon, ", ".join(Array(c.items).map(func(id: StringName) -> String: return String(id)))])
	lines.append("God mode: %s" % ("on" if flow.dev_invulnerable else "off"))
	var run := flow.run
	if run == null or run.outcome != RunState.Outcome.IN_PROGRESS:
		lines.append("No expedition in progress.")
	else:
		lines.append("Expedition: seed %d, floor %d / %d, checkpoint %s, HP %d / %d, gold %d, XP %d" % [run.seed, run.floor_number(),
			run.floor_count(), RunState.Phase.keys()[run.phase], ceili(run.current_health()), roundi(run.max_health()), run.gold, run.xp])
		lines.append("Upgrades: %s" % run.upgrade_summary())
	return lines


func _cmd_gold(args: PackedStringArray) -> String:
	if not _is_int(args, 0):
		return "Usage: /gold <amount>"
	var c := flow.save.character
	c.gold = maxi(c.gold + int(args[0]), 0)
	_save_character()
	return "Banked gold is now %d." % c.gold


func _cmd_xp(args: PackedStringArray) -> String:
	if not _is_int(args, 0) or int(args[0]) < 0:
		return "Usage: /xp <amount>  (0 or more)"
	var c := flow.save.character
	var gained := c.add_xp(int(args[0]), flow.character_config)
	_save_character()
	return "Banked %d XP: level %d (%d / %d XP)%s.%s" % [int(args[0]), c.level, c.xp, flow.character_config.xp_for_next_level(c.level),
		", +%d level%s" % [gained, "s" if gained != 1 else ""] if gained > 0 else "", _next_expedition_note()]


func _cmd_level(args: PackedStringArray) -> String:
	var cfg := flow.character_config
	if not _is_int(args, 0) or int(args[0]) < 1 or int(args[0]) > cfg.max_level:
		return "Usage: /level <1-%d>" % cfg.max_level
	var c := flow.save.character
	c.level = int(args[0])
	c.xp = 0
	c.total_xp = cfg.total_xp_for_level(c.level)
	_save_character()
	return "Level set to %d (+%d max health, +%d Magic Bolt damage over level 1).%s" % [c.level,
		roundi(cfg.max_health_per_level * (c.level - 1)), roundi(cfg.auto_damage_per_level * (c.level - 1)), _next_expedition_note()]


func _cmd_items(_args: PackedStringArray) -> PackedStringArray:
	var lines := PackedStringArray(["Shop items (id: name, price):"])
	for item in flow.character_config.all_items():
		lines.append("  %s: %s, %d gold%s" % [item.id, item.display_name, item.price, "  [owned]" if flow.save.character.owns(item.id) else ""])
	return lines


func _cmd_item(args: PackedStringArray) -> String:
	if args.is_empty():
		return "Usage: /item <id>  (see /items)"
	var item := flow.character_config.item(StringName(args[0]))
	if item == null:
		return "No item '%s'. See /items." % args[0]
	var c := flow.save.character
	if not c.owns(item.id):
		c.items.append(item.id)
	if item.kind == ShopItemData.Kind.WEAPON:
		c.weapon = item.id
	_save_character()
	return "%s is owned%s.%s" % [item.display_name, " and equipped" if item.kind == ShopItemData.Kind.WEAPON else "", _next_expedition_note()]


func _cmd_start(args: PackedStringArray) -> String:
	if flow.screen != GameFlow.Screen.TOWN:
		return "/start only works in town."
	if flow.save_blocked:
		return "The save is damaged; replace it first."
	if not args.is_empty() and not _is_int(args, 0):
		return "Usage: /start [seed]"
	flow.enter_dungeon(0, int(args[0]) if not args.is_empty() else 0)
	return "Expedition started (seed %d)." % flow.run.seed


func _cmd_floor(args: PackedStringArray) -> String:
	var run := flow.run
	if run == null or flow.screen != GameFlow.Screen.MAP:
		return "/floor only works on the map during an expedition."
	if not _is_int(args, 0) or int(args[0]) < 1 or int(args[0]) > run.floor_count():
		return "Usage: /floor <1-%d>" % run.floor_count()
	var target_floor := int(args[0])
	var path: Array[int] = []
	if target_floor > 1:
		# Stand on a room one floor below, reached by a legal route from the entrance,
		# so the saved expedition stays valid. Skipped rooms give nothing.
		var goal := run.map.rows[target_floor - 2][0]
		path = _route_to(run, goal)
	run.visited.assign(path)
	run.current_node = path.back() if not path.is_empty() else -1
	run.pending_offer = []
	run.phase = RunState.Phase.MAP
	flow.checkpoint()
	flow.go_to_map()
	return "Moved: the next room you choose is on floor %d%s." % [target_floor, " (the Goblin King)" if target_floor == run.floor_count() else ""]


func _cmd_boss(_args: PackedStringArray) -> String:
	if flow.run == null:
		return "/boss only works on the map during an expedition."
	return _cmd_floor(PackedStringArray([str(flow.run.floor_count())]))


func _cmd_win(_args: PackedStringArray) -> String:
	var encounter := flow.encounter
	if flow.screen not in [GameFlow.Screen.PLAYING, GameFlow.Screen.PAUSED] or encounter == null or not encounter.is_running():
		return "/win only works during a fight."
	flow.close_dev_console()
	if flow.screen == GameFlow.Screen.PAUSED:
		flow.set_paused(false)
	if encounter.is_boss_room():
		encounter.boss.activate_now()
		encounter.boss.take_hit(encounter.boss.health.current * 10.0 + 1000000.0)
	else:
		encounter.elapsed = encounter.data.duration
	return "Fight won."


func _cmd_die(_args: PackedStringArray) -> String:
	var encounter := flow.encounter
	if flow.screen not in [GameFlow.Screen.PLAYING, GameFlow.Screen.PAUSED] or encounter == null or not encounter.is_running():
		return "/die only works during a fight."
	flow.close_dev_console()
	if flow.screen == GameFlow.Screen.PAUSED:
		flow.set_paused(false)
	encounter.player.debug_invulnerable = false
	encounter.player.health.take_damage(encounter.player.health.current + 1.0)
	return "You died."


func _cmd_god(_args: PackedStringArray) -> String:
	flow.dev_invulnerable = not flow.dev_invulnerable
	if flow.encounter != null and is_instance_valid(flow.encounter.player):
		flow.encounter.player.debug_invulnerable = flow.dev_invulnerable
	return "God mode %s: you %s take damage in fights." % ["on" if flow.dev_invulnerable else "off", "do not" if flow.dev_invulnerable else "now"]


func _cmd_heal(_args: PackedStringArray) -> String:
	var run := _active_run()
	if run == null:
		return "/heal only works during an expedition."
	if flow.screen in [GameFlow.Screen.PLAYING, GameFlow.Screen.PAUSED] and flow.encounter != null:
		var player := flow.encounter.player
		player.health.heal(player.health.max_health)
		return "Healed to full."
	run.health = -1.0  # full
	_save_run()
	return "Healed to full (%d)." % roundi(run.max_health())


func _cmd_rungold(args: PackedStringArray) -> String:
	var run := _active_run()
	if run == null:
		return "/rungold only works during an expedition."
	if not _is_int(args, 0):
		return "Usage: /rungold <amount>"
	run.gold = maxi(run.gold + int(args[0]), 0)
	_save_run()
	return "Carried gold is now %d (banked only if the expedition succeeds)." % run.gold


func _cmd_upgrades(_args: PackedStringArray) -> PackedStringArray:
	var run := _active_run()
	var pool := run.expedition.upgrade_pool if run != null else flow.dungeons[0].upgrade_pool
	var lines := PackedStringArray(["Upgrades (id: name, rarity, your level / max):"])
	for upgrade in pool:
		lines.append("  %s: %s, %s, %d / %d" % [upgrade.id, upgrade.display_name, UpgradeData.rarity_name(upgrade.rarity),
			run.stacks_of(upgrade.id) if run != null else 0, upgrade.max_stacks])
	return lines


func _cmd_upgrade(args: PackedStringArray) -> String:
	var run := _active_run()
	if run == null:
		return "/upgrade only works during an expedition."
	if args.is_empty() or (args.size() > 1 and (not _is_int(args, 1) or int(args[1]) < 1)):
		return "Usage: /upgrade <id> [levels]  (see /upgrades)"
	var upgrade := run.upgrade_by_id(StringName(args[0]))
	if upgrade == null:
		return "No upgrade '%s'. See /upgrades." % args[0]
	var wanted := int(args[1]) if args.size() > 1 else 1
	var gained := 0
	while gained < wanted and run.stacks_of(upgrade.id) < upgrade.max_stacks:
		run.gain_upgrade(upgrade)
		gained += 1
	_save_run()
	var note := "  It takes effect in the next fight." if flow.screen in [GameFlow.Screen.PLAYING, GameFlow.Screen.PAUSED] else ""
	return "%s: +%d level%s, now %d / %d.%s" % [upgrade.display_name, gained, "s" if gained != 1 else "", run.stacks_of(upgrade.id), upgrade.max_stacks, note]


func _cmd_reset(args: PackedStringArray) -> String:
	if args.is_empty() or args[0] != "confirm":
		return "This deletes your character, gold, items, history and any expedition. Type /reset confirm to do it."
	flow.dev_reset_save()
	return "Fresh save: a new level-1 adventurer. Settings were kept."


# --- Helpers --------------------------------------------------------------------

func _active_run() -> RunState:
	var run := flow.run
	return run if run != null and run.outcome == RunState.Outcome.IN_PROGRESS else null


## Saves a character change and refreshes the town if it is showing.
func _save_character() -> void:
	flow.write_save()
	if flow.screen == GameFlow.Screen.TOWN:
		flow.refresh_screen()


## Saves an expedition change at its current checkpoint (not during a fight, whose
## entry checkpoint must stay as it was) and refreshes the map if it is showing.
func _save_run() -> void:
	if flow.screen not in [GameFlow.Screen.PLAYING, GameFlow.Screen.PAUSED]:
		flow.checkpoint()
	if flow.screen == GameFlow.Screen.MAP:
		flow.refresh_screen()


func _next_expedition_note() -> String:
	return "  Your current expedition keeps the stats it started with." if _active_run() != null else ""


## Shortest legal route from the entrance to `goal` (inclusive).
func _route_to(run: RunState, goal: int) -> Array[int]:
	var parents := {}
	var queue: Array[int] = []
	for id in run.map.start_nodes():
		parents[id] = -1
		queue.append(id)
	while not queue.is_empty():
		var id: int = queue.pop_front()
		if id == goal:
			var path: Array[int] = []
			while id != -1:
				path.push_front(id)
				id = parents[id]
			return path
		for nxt in run.map.node(id).next:
			if not parents.has(nxt):
				parents[nxt] = id
				queue.append(nxt)
	return []


static func _is_int(args: PackedStringArray, index: int) -> bool:
	return index < args.size() and args[index].is_valid_int()
