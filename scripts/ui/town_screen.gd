class_name TownScreen
extends CanvasLayer
## Town hub: dungeon selection (by rank), the character sheet, equipment, the shop,
## expedition history and audio settings. Presentational: it reads the save and
## emits requests; GameFlow changes and saves the character. Stats shown here come
## from PlayerStats, the same calculation the game uses.

signal enter_dungeon_requested(index: int)
signal settings_changed(settings: Dictionary)
signal new_save_requested
signal buy_requested(item_id: StringName)
signal equip_requested(item_id: StringName)

const RANKS := ["F", "E", "D", "C", "B", "A", "S"]
const MUTED := Color(0.72, 0.75, 0.82)
const ACCENT := Color("8e6cff")
const GOLD := Color("ffcf4a")

var _content: VBoxContainer
var _message: Label
var _save: SaveData
var _config: CharacterConfig
var _dungeons: Array[ExpeditionData] = []
var _tab: String = "dungeons"
var _blocked: bool = false
var _summary: Label
var sliders: Dictionary = {}
## Shop and equipment buttons by item id (for tests and the screenshot tool).
var item_buttons: Dictionary = {}


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func show_town(save: SaveData, dungeons: Array[ExpeditionData], config: CharacterConfig, message: String = "") -> void:
	_save = save
	_dungeons = dungeons
	_config = config
	_message.text = message
	_message.visible = message != ""
	show_tab(_tab)
	visible = true


func show_tab(tab: String) -> void:
	_tab = tab
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	sliders.clear()
	item_buttons.clear()
	_summary.text = "Level %d adventurer\n%d gold" % [_save.character.level, _save.character.gold]
	match tab:
		"dungeons":
			_heading("Choose a dungeon")
			for rank in RANKS:
				var dungeon := _dungeon_of_rank(rank)
				if dungeon != null:
					_text("RANK %s  ·  %s" % [rank, dungeon.display_name], 20, Color.WHITE)
					_text("Branching map: fights, elites, treasure, mysteries, a merchant, rest stops and exits, then the Goblin King. About 5–10 minutes.", 14, MUTED)
					var enter := _button("Enter %s   (Enter)" % dungeon.display_name)
					enter.disabled = _blocked
					enter.pressed.connect(func() -> void: enter_dungeon_requested.emit(_dungeons.find(dungeon)))
				else:
					_text("RANK %s  ·  Sealed — not yet discovered" % rank, 15, Color(MUTED, 0.5))
		"character":
			_character_tab()
		"equipment":
			_equipment_tab()
		"shop":
			_shop_tab()
		"history":
			_heading("Expedition history")
			if _save.history.is_empty():
				_text("No expeditions yet.", 15, MUTED)
			for entry in _save.history.slice(0, 10):
				var levels := ""
				if int(entry.get("level_after", 0)) > int(entry.get("level_before", 0)):
					levels = "  ·  level %d → %d" % [int(entry["level_before"]), int(entry["level_after"])]
				_text("%s  ·  %s  ·  %s  ·  floor %d/%d  ·  %s\n+%d XP  +%d gold banked%s  ·  %d kills  ·  %s" % [
					str(entry.get("date", "")).substr(0, 16), entry.get("dungeon", "?"), str(entry.get("result", "?")).to_upper(),
					int(entry.get("floor", 0)), int(entry.get("floors", 0)), Hud.format_time(float(entry.get("time", 0.0))),
					int(entry.get("xp_banked", 0)), int(entry.get("gold_banked", 0)), levels, int(entry.get("kills", 0)), entry.get("upgrades", "")], 13, Color.WHITE)
		"settings":
			_heading("Settings")
			for key: String in ["master", "music", "sfx"]:
				_slider(key, {"master": "Master volume", "music": "Music volume", "sfx": "Sound effects volume"}[key])
			_text("In the browser, sound starts after your first click or key press.\nF3 toggles the performance overlay.", 14, MUTED)


func _character_tab() -> void:
	var c := _save.character
	_heading("Adventurer  ·  level %d" % c.level)
	_text("XP   %d / %d to level %d   (%d XP banked in total)\nGold   %d" % [c.xp, _config.xp_for_next_level(c.level), c.level + 1, c.total_xp, c.gold], 18, Color.WHITE)
	var sheet := StatSheet.new()
	PlayerStats.build(sheet, _config.player_data, _config.weapon_data, _config.ability_data, c.loadout(_config))
	var interval := _config.weapon_data.base_attack_interval / sheet.get_value(StatSheet.ATTACK_SPEED)
	_text("Max health %d   ·   Magic Bolt %d damage every %.2f s   ·   Arcane Burst %d damage, %.1f s cooldown   ·   Speed %d   ·   Dash every %.1f s" % [
		roundi(sheet.get_value(StatSheet.MAX_HEALTH)), roundi(sheet.get_value(StatSheet.AUTO_DAMAGE)), interval,
		roundi(sheet.get_value(StatSheet.ACTIVE_DAMAGE)), sheet.get_value(StatSheet.ACTIVE_COOLDOWN),
		roundi(sheet.get_value(StatSheet.MOVE_SPEED)), sheet.get_value(StatSheet.DASH_COOLDOWN)], 15, Color.WHITE)
	_text("Each level: +%d max health and +%d Magic Bolt damage. Levels are gained when an expedition ends and its XP is banked." % [
		roundi(_config.max_health_per_level), roundi(_config.auto_damage_per_level)], 14, MUTED)
	var talent := _config.talent(c.talent)
	if talent != null:
		_text("Talent: %s" % talent.display_name, 18, GOLD)
		_text(talent.description, 14, MUTED)
	_text("Expeditions %d  ·  victories %d  ·  extractions %d  ·  defeats %d" % [c.stats["expeditions"],
		c.stats["victories"], c.stats["extractions"], c.stats["defeats"]], 15, MUTED)


func _equipment_tab() -> void:
	var c := _save.character
	_heading("Equipment")
	var equipped := _config.item(c.weapon)
	_text("Weapon slot:  %s" % (equipped.display_name if equipped != null else "empty"), 18, Color.WHITE)
	if equipped != null:
		_text(equipped.description, 14, MUTED)
	var others := false
	for item in _config.all_items():
		if item.kind != ShopItemData.Kind.WEAPON or not c.owns(item.id) or item.id == c.weapon:
			continue
		others = true
		var button := _button("Equip %s  —  %s" % [item.display_name, item.description])
		button.disabled = _blocked
		button.pressed.connect(func() -> void: equip_requested.emit(item.id))
		item_buttons[item.id] = button
	if not others:
		_text("No other weapons owned. The shop sells better ones.", 14, MUTED)
	_text("Skills", 20, ACCENT)
	var learned := false
	for item in _config.all_items():
		if item.kind == ShopItemData.Kind.SKILL and c.owns(item.id):
			learned = true
			_text("%s: %s" % [item.display_name, item.description], 15, Color.WHITE)
	if not learned:
		_text("No permanent skill upgrades yet. The shop teaches them.", 14, MUTED)
	_text("Equipment and skills are permanent: they are never lost, even on a defeat.", 14, MUTED)


func _shop_tab() -> void:
	var c := _save.character
	_heading("Arcanist's shop")
	_text("Spend banked gold on permanent items.   Gold   %d" % c.gold, 16, GOLD)
	for item in _config.shop_items:
		_text("%s  ·  %s  ·  %d gold" % [item.display_name, ShopItemData.kind_name(item.kind), item.price], 18, Color.WHITE)
		_text(item.description, 14, MUTED)
		var button := _button("Owned" if c.owns(item.id) else "Buy for %d gold" % item.price)
		button.disabled = _blocked or not TownShop.can_buy(c, item)
		button.pressed.connect(func() -> void: buy_requested.emit(item.id))
		item_buttons[item.id] = button
	if _blocked:
		_text("The shop is closed until the damaged save is replaced (see above).", 14, Color("ffb14a"))


func _dungeon_of_rank(rank: String) -> ExpeditionData:
	for dungeon in _dungeons:
		if dungeon.rank == rank:
			return dungeon
	return null


func _heading(text: String) -> void:
	_text(text, 26, ACCENT)


func _text(text: String, size: int, color: Color) -> Label:
	var label := Hud._make_label(text, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(600, 0)
	_content.add_child(label)
	return label


func _button(text: String) -> Button:
	var button := MenuOverlay._make_button()
	button.text = text
	button.custom_minimum_size = Vector2(320, 40)
	button.pressed.connect(func() -> void: Sfx.play(&"click"))
	_content.add_child(button)
	return button


func _slider(key: String, label: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_label := Hud._make_label(label, 15, Color.WHITE)
	name_label.custom_minimum_size = Vector2(220, 0)
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = _save.settings.get(key, 0.8)
	slider.custom_minimum_size = Vector2(260, 24)
	slider.focus_mode = Control.FOCUS_NONE
	var value_label := Hud._make_label("%d%%" % roundi(slider.value * 100.0), 15, MUTED)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = "%d%%" % roundi(v * 100.0)
		_save.settings[key] = v
		settings_changed.emit(_save.settings))
	row.add_child(slider)
	row.add_child(value_label)
	_content.add_child(row)
	sliders[key] = slider


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color("0e1018")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	root.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(columns)
	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	nav.custom_minimum_size = Vector2(300, 0)
	nav.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(nav)
	var title := Hud._make_label("EMBERWATCH", 40, ACCENT)
	nav.add_child(title)
	nav.add_child(Hud._make_label("The adventurers' town", 15, MUTED))
	_summary = Hud._make_label("", 16, GOLD)
	nav.add_child(_summary)
	for entry: Array in [["dungeons", "Enter a dungeon"], ["character", "Character"], ["equipment", "Equipment"], ["shop", "Shop"], ["history", "Expedition history"], ["settings", "Settings"]]:
		var button := MenuOverlay._make_button()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(260, 42)
		button.pressed.connect(func() -> void:
			Sfx.play(&"click")
			show_tab(entry[0]))
		nav.add_child(button)
	nav.add_child(Hud._make_label(GameFlow.build_label(), 11, Color(MUTED, 0.6)))
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(right)
	_message = Hud._make_label("", 15, Color("ffb14a"))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(600, 0)
	right.add_child(_message)
	var new_save := MenuOverlay._make_button()
	new_save.text = "Start a fresh save (keeps the damaged file as .corrupt)"
	new_save.visible = false
	new_save.name = "NewSave"
	new_save.pressed.connect(func() -> void: new_save_requested.emit())
	right.add_child(new_save)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_content)


func set_save_blocked(blocked: bool) -> void:
	_blocked = blocked
	var button := find_child("NewSave", true, false) as Button
	if button != null:
		button.visible = blocked
