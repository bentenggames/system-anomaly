class_name RewardOverlay
extends CanvasLayer
## Between-room reward screen: three upgrade cards (click, or press 1/2/3).
## Presentational only; GameFlow applies the choice.

signal chosen(index: int)

const MUTED := Color(0.72, 0.75, 0.82)
const CARD_SIZE := Vector2(250, 236)

var _title: Label
var _subtitle: Label
var _cards: HBoxContainer
var _build: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


## Fills the cards from the run's current offer.
func show_offer(run: RunState, max_health: float, gold_gained: int = 0) -> void:
	var elite := run.current() != null and run.current().type == MapNode.Type.ELITE
	_title.text = "ELITE DEFEATED" if elite else "FIGHT WON"
	var heal_pct := roundi(run.expedition.heal_on_clear_fraction * 100.0)
	_subtitle.text = "+%d gold   ·   health +%d%%  (%d / %d)%s" % [gold_gained, heal_pct, ceili(run.current_health()), roundi(max_health),
		"   ·   rarer choices" if elite else ""]
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var offer := run.get_offer()
	for i in offer.size():
		_cards.add_child(_make_card(i, offer[i], run.stacks_of(offer[i].id)))
	var owned: PackedStringArray = []
	for entry in run.owned():
		owned.append("%s ×%d" % [entry["upgrade"].display_name, entry["stacks"]])
	_build.text = "Your build: " + (", ".join(owned) if not owned.is_empty() else "no upgrades yet")
	visible = true


func card_count() -> int:
	return _cards.get_child_count()


func _make_card(index: int, upgrade: UpgradeData, owned: int) -> Button:
	var rarity_color := UpgradeData.rarity_color(upgrade.rarity)
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color("141826"), "hover": Color("1f2540"), "pressed": Color("2c2560")}[state]
		style.border_color = rarity_color if state != "normal" else rarity_color.darkened(0.35)
		style.set_border_width_all(3 if state != "normal" else 2)
		style.set_corner_radius_all(4)
		card.add_theme_stylebox_override(state, style)
	card.pressed.connect(func() -> void: chosen.emit(index))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	box.add_child(_label("[%d]   %s" % [index + 1, UpgradeData.rarity_name(upgrade.rarity).to_upper()], 12, rarity_color))
	box.add_child(_label(upgrade.display_name, 21, Color.WHITE))
	var description := _label(upgrade.description, 15, Color(0.86, 0.88, 0.94))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(CARD_SIZE.x - 30.0, 0)
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(description)
	var level := "New  ·  max %d" % upgrade.max_stacks if owned == 0 else "Level %d → %d  of %d" % [owned, owned + 1, upgrade.max_stacks]
	box.add_child(_label(level, 13, MUTED))
	return card


static func _label(text: String, size: int, color: Color) -> Label:
	var label := Hud._make_label(text, size, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	_title = _label("", 40, Color("7be07b"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_subtitle = _label("", 16, MUTED)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)
	var prompt := _label("Choose an upgrade", 20, Color.WHITE)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(prompt)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 18)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_cards)
	var hint := _label("Click a card or press 1, 2 or 3", 14, MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	_build = _label("", 13, Color(MUTED, 0.85))
	_build.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_build.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build.custom_minimum_size = Vector2(800, 0)
	box.add_child(_build)
