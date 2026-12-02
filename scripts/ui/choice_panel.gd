class_name ChoicePanel
extends CanvasLayer
## Panel for map nodes outside combat (treasure, mystery, merchant, rest, extraction)
## and for the settlement screen: a title, text and up to 5 numbered options.
## Presentational only; GameFlow owns what each option does.

signal option_chosen(index: int)

const MUTED := Color(0.72, 0.75, 0.82)

var _title: Label
var _subtitle: Label
var _body: Label
var _options: VBoxContainer
var _style: StyleBoxFlat
var _labels: PackedStringArray = []


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


## options: [{"label": String, "enabled": bool}]
func show_panel(title: String, subtitle: String, body: String, options: Array[Dictionary], accent: Color) -> void:
	_title.text = title
	_title.label_settings.font_color = accent
	_subtitle.text = subtitle
	_subtitle.visible = subtitle != ""
	_body.text = body
	_body.visible = body != ""
	_style.border_color = accent
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	_labels = PackedStringArray()
	for i in options.size():
		var button := MenuOverlay._make_button()
		button.text = "[%d]   %s" % [i + 1, options[i]["label"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(560, 42)
		button.disabled = not options[i].get("enabled", true)
		button.pressed.connect(_on_pressed.bind(i))
		_options.add_child(button)
		_labels.append(options[i]["label"])
	visible = true


func option_labels() -> PackedStringArray:
	return _labels


func is_option_enabled(index: int) -> bool:
	if index < 0 or index >= _options.get_child_count():
		return false
	return not (_options.get_child(index) as Button).disabled


func get_title() -> String:
	return _title.text


func get_body() -> String:
	return _body.text


func _on_pressed(index: int) -> void:
	option_chosen.emit(index)


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.bg_color = MenuOverlay.PANEL_COLOR
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(4)
	_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", _style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(600, 0)
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_title = Hud._make_label("", 36)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_subtitle = Hud._make_label("", 16, MUTED)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)
	_body = Hud._make_label("", 16)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(560, 0)
	box.add_child(_body)
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 8)
	_options.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_options)
	var hint := Hud._make_label("Press the number or click an option", 13, MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
