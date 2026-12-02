class_name Hud
extends CanvasLayer
## In-combat HUD. Displays values owned by the encounter and player; contains no game rules.

const MARGIN := 16.0
const MUTED := Color(0.72, 0.75, 0.82)
const XP_COLOR := Color("ffd54a")
const HEALTH_COLOR := Color("e0474c")
const TIME_COLOR := Color("8e6cff")
const WARNING_COLOR := Color("ff6b5a")

var _encounter: Encounter
var _root: Control
var _hp_bar: MeterBar
var _timer_label: Label
var _time_bar: MeterBar
var _elapsed_label: Label
var _kills_label: Label
var _xp_label: Label
var _dash_slot: CooldownSlot
var _burst_slot: CooldownSlot
var _room_label: Label
var _gold_label: Label
var _boss_bar: MeterBar
var _upgrades_label: Label
var _run: RunState


func _ready() -> void:
	layer = 1
	_build()


func bind(encounter: Encounter, run: RunState = null) -> void:
	_encounter = encounter
	_run = run
	var boss_room := encounter.is_boss_room()
	_boss_bar.visible = boss_room
	_time_bar.visible = not boss_room
	# Boss rooms keep the top of the screen clear: no big countdown, just the boss bar.
	_timer_label.visible = not boss_room
	if run != null:
		var elite := run.current() != null and run.current().type == MapNode.Type.ELITE
		_room_label.text = ("BOSS  ·  %s" if boss_room else "FLOOR %d/%d  ·  %%s%s" % [run.floor_number(), run.floor_count(), "  ·  ELITE" if elite else ""]) % encounter.data.display_name.to_upper()
		_gold_label.text = "GOLD  %d" % run.gold
		var lines: PackedStringArray = []
		for entry in run.owned():
			lines.append("%s ×%d" % [entry["upgrade"].display_name, entry["stacks"]] if entry["stacks"] > 1 else entry["upgrade"].display_name)
		_upgrades_label.text = "\n".join(lines)
	else:
		_room_label.text = encounter.data.display_name.to_upper()
		_upgrades_label.text = ""
		_gold_label.text = ""
	encounter.kills_changed.connect(_on_kills_changed)
	encounter.xp_changed.connect(_on_xp_changed)
	encounter.player.health_changed.connect(_on_health_changed)
	_burst_slot.title = encounter.player.ability_data.display_name.to_upper()
	_on_kills_changed(encounter.kills)
	_on_xp_changed(encounter.xp)
	_on_health_changed(encounter.player.health.current, encounter.player.health.max_health)
	_process(0.0)


func _process(_delta: float) -> void:
	if not is_instance_valid(_encounter) or _encounter.player == null:
		return
	var duration := _encounter.data.duration
	if _encounter.is_boss_room():
		# Boss rooms have no time limit: show elapsed time and the boss's health.
		_elapsed_label.text = "ELAPSED %s" % format_time(floorf(_encounter.elapsed))
		var boss := _encounter.boss
		if is_instance_valid(boss):
			_boss_bar.ratio = boss.health.ratio()
			var king := boss.controller as GoblinKingController
			var stage := king.stage if king != null else 1
			_boss_bar.text = "%s   ·   PHASE %d%s" % [boss.data.display_name.to_upper(), stage, "   ·   VULNERABLE" if boss.is_vulnerable() else ""]
		else:
			_boss_bar.ratio = 0.0
	else:
		var remaining := _encounter.get_remaining_time()
		_timer_label.text = format_time(ceilf(remaining))
		_set_timer_color(WARNING_COLOR if remaining <= 10.0 else Color.WHITE)
		_time_bar.ratio = _encounter.elapsed / duration if duration > 0.0 else 1.0
		_elapsed_label.text = "ELAPSED %s / %s" % [format_time(floorf(_encounter.elapsed)), format_time(duration)]
	var player := _encounter.player
	_dash_slot.set_state(player.dash_cooldown.remaining, player.dash_cooldown.ratio_remaining())
	var burst := player.active_ability.cooldown
	_burst_slot.set_state(burst.remaining, burst.ratio_remaining())


func _set_timer_color(color: Color) -> void:
	if _timer_label.label_settings.font_color != color:
		_timer_label.label_settings.font_color = color


func get_room_text() -> String:
	return _room_label.text


func is_boss_bar_visible() -> bool:
	return _boss_bar.visible


## Formats whole seconds as M:SS.
static func format_time(seconds: float) -> String:
	var total := maxi(int(seconds), 0)
	return "%d:%02d" % [floori(total / 60.0), total % 60]


func get_timer_text() -> String:
	return _timer_label.text


func _on_health_changed(current: float, maximum: float) -> void:
	_hp_bar.ratio = current / maximum
	_hp_bar.text = "%d / %d" % [ceili(current), roundi(maximum)]


func _on_kills_changed(kills: int) -> void:
	_kills_label.text = "KILLS  %d" % kills


func _on_xp_changed(xp: int) -> void:
	_xp_label.text = "XP  %d" % xp


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var hp_box := VBoxContainer.new()
	hp_box.add_theme_constant_override("separation", 4)
	hp_box.add_child(_make_label("HEALTH", 13, MUTED))
	_hp_bar = MeterBar.new()
	_hp_bar.custom_minimum_size = Vector2(260, 26)
	_hp_bar.fill_color = HEALTH_COLOR
	hp_box.add_child(_hp_bar)
	_place(hp_box, Vector2(0, 0), Vector2(MARGIN, MARGIN), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)

	var timer_box := VBoxContainer.new()
	timer_box.add_theme_constant_override("separation", 2)
	_boss_bar = MeterBar.new()
	_boss_bar.custom_minimum_size = Vector2(520, 24)
	_boss_bar.fill_color = Color("b3261e")
	_boss_bar.marker = 0.5  # phase 2 threshold
	_boss_bar.visible = false
	timer_box.add_child(_boss_bar)
	_timer_label = _make_label("1:00", 36)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_timer_label)
	_time_bar = MeterBar.new()
	_time_bar.custom_minimum_size = Vector2(240, 8)
	_time_bar.fill_color = TIME_COLOR
	_time_bar.ratio = 0.0
	timer_box.add_child(_time_bar)
	_elapsed_label = _make_label("", 12, MUTED)
	_elapsed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_elapsed_label)
	_room_label = _make_label("", 13, Color("c9b8ff"))
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_room_label)
	_place(timer_box, Vector2(0.5, 0), Vector2(0, 8), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)

	var score_box := VBoxContainer.new()
	_kills_label = _make_label("", 20)
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_box.add_child(_kills_label)
	_xp_label = _make_label("", 20, XP_COLOR)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_box.add_child(_xp_label)
	_gold_label = _make_label("", 16, Color("ffcf4a"))
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_box.add_child(_gold_label)
	_place(score_box, Vector2(1, 0), Vector2(-MARGIN, MARGIN), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 12)
	_dash_slot = CooldownSlot.new()
	_dash_slot.title = "DASH"
	_dash_slot.key_hint = "SPACE"
	_dash_slot.accent = Color("59d0ff")
	slots.add_child(_dash_slot)
	_burst_slot = CooldownSlot.new()
	_burst_slot.title = "BURST"
	_burst_slot.key_hint = "Q · AIM MOUSE"
	_burst_slot.accent = Color("ff9a3c")
	slots.add_child(_burst_slot)
	# Bottom-left corner keeps the bottom centre of the arena (and telegraphs) visible.
	_place(slots, Vector2(0, 1), Vector2(MARGIN, -MARGIN), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)

	_upgrades_label = _make_label("", 13, Color("c9b8ff"))
	_upgrades_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_upgrades_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_place(_upgrades_label, Vector2(1, 1), Vector2(-MARGIN, -MARGIN), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)

	var hint := _make_label("WASD/ARROWS move   SPACE dash   Q burst at mouse   ESC/P pause", 12, Color(MUTED, 0.7))
	_place(hint, Vector2(0.5, 1), Vector2(0, -6), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)


## Anchors `control` to a point of the screen and lets it grow from there.
func _place(control: Control, anchor: Vector2, offset: Vector2, grow_h: Control.GrowDirection, grow_v: Control.GrowDirection) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = offset.x
	control.offset_right = offset.x
	control.offset_top = offset.y
	control.offset_bottom = offset.y
	control.grow_horizontal = grow_h
	control.grow_vertical = grow_v
	_root.add_child(control)


static func _make_label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = color
	settings.outline_size = 5
	settings.outline_color = Color(0, 0, 0, 0.9)
	label.label_settings = settings
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
