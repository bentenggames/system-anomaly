class_name MapScreen
extends CanvasLayer
## Expedition map screen: the map, run status, and a preview of the hovered room.

signal node_chosen(id: int)

const MUTED := Color(0.72, 0.75, 0.82)

var view: MapView
var _run: RunState
var _header: Label
var _status: Label
var _preview: Label
var _hint: Label


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


## `warning` is shown in the status panel (e.g. a failed save).
func show_map(run: RunState, warning: String = "") -> void:
	_run = run
	view.run = run
	view.hovered = -1
	_header.text = "%s  ·  RANK %s\nNEXT: FLOOR %d / %d" % [run.expedition.display_name.to_upper(), run.expedition.rank,
		mini(run.visited.size() + 1, run.floor_count()), run.floor_count()]
	_status.text = "Level %d     HP %d / %d     Gold %d     XP %d\nUpgrades: %s" % [run.loadout.level, ceili(run.current_health()), roundi(run.max_health()),
		run.gold, run.xp, run.upgrade_summary()]
	if warning != "":
		_status.text += "\n\n" + warning
	var first := run.available_nodes()
	_preview.text = describe(run, first[0]) if not first.is_empty() else ""
	visible = true


## Text preview of what a room holds.
static func describe(run: RunState, id: int) -> String:
	var n := run.map.node(id)
	var dungeon := run.expedition
	match n.type:
		MapNode.Type.COMBAT:
			return "FIGHT — %s\n%d s · %s\nReward: choose 1 of 3 upgrades, %d–%d gold" % [n.encounter.display_name, roundi(n.encounter.duration),
				_enemy_names(n.encounter), dungeon.combat_gold.x, dungeon.combat_gold.y]
		MapNode.Type.ELITE:
			return "ELITE — %s\n%d s · %s · much tougher\nReward: rarer upgrade choice, %d–%d gold" % [n.encounter.display_name,
				roundi(n.encounter.duration), _enemy_names(n.encounter), dungeon.elite_gold.x, dungeon.elite_gold.y]
		MapNode.Type.TREASURE:
			return "TREASURE\nA chest: %d–%d gold and a free upgrade" % [dungeon.treasure_gold.x, dungeon.treasure_gold.y]
		MapNode.Type.EVENT:
			return "MYSTERY\nSomething stirs in the dark. Choices with risks and rewards."
		MapNode.Type.MERCHANT:
			return "MERCHANT\nSpend gold on upgrades (%d / %d / %d) or healing" % [dungeon.merchant_prices[0], dungeon.merchant_prices[1], dungeon.merchant_prices[2]]
		MapNode.Type.REST:
			return "REST STOP\nHeal %d%% of max health, or train one of your upgrades" % roundi(dungeon.rest_heal_fraction * 100.0)
		MapNode.Type.EXTRACTION:
			return "EXIT TUNNEL\nLeave now and keep 100% of your XP and gold, or press on"
		MapNode.Type.BOSS:
			return "BOSS — THE GOBLIN KING\nWin to bank everything and complete the expedition"
	return ""


static func _enemy_names(encounter: EncounterData) -> String:
	var names: PackedStringArray = []
	for entry in encounter.spawn_table:
		if not entry.enemy.display_name in names:
			names.append(entry.enemy.display_name + "s")
	return ", ".join(names)


func _on_hovered(id: int) -> void:
	if _run != null and id >= 0:
		_preview.text = describe(_run, id)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("0c0e13")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	root.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(columns)
	view = MapView.new()
	view.custom_minimum_size = Vector2(640, 0)
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.node_chosen.connect(func(id: int) -> void: node_chosen.emit(id))
	view.hovered_changed.connect(_on_hovered)
	columns.add_child(view)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(380, 0)
	side.add_theme_constant_override("separation", 14)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(side)
	_header = Hud._make_label("", 18, Color("c9b8ff"))
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_header)
	_status = Hud._make_label("", 15)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_status)
	_preview = Hud._make_label("", 16, Color("ffe7a8"))
	_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview.custom_minimum_size = Vector2(360, 120)
	side.add_child(_preview)
	_hint = Hud._make_label("Choose a highlighted room (click, or press 1–4 from left to right). The path climbs to the Goblin King.\nThe expedition is saved at the start of every room.\n\nX fight · horned elite · chest · ? mystery · $ merchant · tent rest · ^ exit", 13, MUTED)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_hint)
