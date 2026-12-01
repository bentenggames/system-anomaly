class_name MenuOverlay
extends CanvasLayer
## Centred panel used for the start, pause and result screens. Purely presentational:
## the flow controller decides what to show and handles the button signals.

signal primary_pressed
signal secondary_pressed

const PANEL_COLOR := Color(0.07, 0.08, 0.12, 0.96)
const BORDER_COLOR := Color("8e6cff")
const MUTED := Color(0.72, 0.75, 0.82)

var _title: Label
var _subtitle: Label
var _body: Label
var _primary: Button
var _secondary: Button
var _hint: Label
var _footer: Label
var _panel_style: StyleBoxFlat


func _ready() -> void:
	layer = 10
	_build()
	visible = false


func show_screen(title: String, subtitle: String, body: String, primary_text: String, secondary_text: String, hint: String, accent: Color = BORDER_COLOR) -> void:
	_title.text = title
	_title.label_settings.font_color = accent
	_subtitle.text = subtitle
	_subtitle.visible = subtitle != ""
	_body.text = body
	_body.visible = body != ""
	_primary.text = primary_text
	_primary.visible = primary_text != ""
	_secondary.text = secondary_text
	_secondary.visible = secondary_text != ""
	_hint.text = hint
	_hint.visible = hint != ""
	_panel_style.border_color = accent
	visible = true


func hide_overlay() -> void:
	visible = false


func get_title() -> String:
	return _title.text


func set_footer(text: String) -> void:
	_footer.text = text


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks outside buttons reach the flow controller
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = PANEL_COLOR
	_panel_style.border_color = BORDER_COLOR
	_panel_style.set_border_width_all(2)
	_panel_style.set_corner_radius_all(4)
	_panel_style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", _panel_style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(500, 0)
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	_title = Hud._make_label("", 44)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_subtitle = Hud._make_label("", 18, MUTED)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)
	_body = Hud._make_label("", 16)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_body)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(buttons)
	_primary = _make_button()
	_primary.pressed.connect(primary_pressed.emit)
	buttons.add_child(_primary)
	_secondary = _make_button()
	_secondary.pressed.connect(secondary_pressed.emit)
	buttons.add_child(_secondary)

	_hint = Hud._make_label("", 14, MUTED)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)

	_footer = Hud._make_label("", 11, Color(MUTED, 0.6))
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_footer)


static func _make_button() -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(160, 40)
	# Keyboard shortcuts are handled by the flow controller; buttons never take focus so
	# Space/Enter cannot trigger them by accident.
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 18)
	for state: String in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": Color("1c2030"), "hover": Color("2c3250"), "pressed": Color("3a2f6b")}[state]
		style.border_color = BORDER_COLOR if state != "normal" else Color("4a4f66")
		style.set_border_width_all(2)
		style.set_corner_radius_all(3)
		button.add_theme_stylebox_override(state, style)
	return button
