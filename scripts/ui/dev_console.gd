class_name DevConsole
extends CanvasLayer
## Developer console for playtesting: ` (backquote) or F2 opens and closes it, Esc
## closes it, Enter runs a command, Up/Down recall earlier lines. Presentational only:
## GameFlow runs the commands (DevCommands) and pauses the game while it is open.
## Disabled in the stable build.

signal command_submitted(text: String)
signal opened
signal closed

const MAX_LINES := 300
const BACKGROUND := Color(0.03, 0.035, 0.06, 1.0)
const TEXT := Color(0.86, 0.9, 0.95)
const ECHO := Color("9fe8ff")

## False in the stable build: the toggle key does nothing.
var enabled: bool = true
var _log: RichTextLabel
var _entry: LineEdit
var _history: PackedStringArray = []
var _history_index: int = -1


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false


func is_open() -> bool:
	return visible


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	if not enabled or visible:
		return
	visible = true
	if _log.get_parsed_text().strip_edges() == "":
		print_line("Developer console. Type /help for every command.", ECHO)
	_entry.grab_focus()
	opened.emit()


func close() -> void:
	if not visible:
		return
	_entry.release_focus()
	visible = false
	closed.emit()


func print_line(text: String, color: Color = TEXT) -> void:
	_log.push_color(color)
	_log.add_text(text + "\n")
	_log.pop()
	if _log.get_paragraph_count() > MAX_LINES:
		_log.remove_paragraph(0)


func clear() -> void:
	_log.clear()


## Everything printed so far (for tests).
func log_text() -> String:
	return _log.get_parsed_text()


## Runs `text` as if typed and submitted (tests use this too).
func submit(text: String) -> void:
	_on_submitted(text)


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event.is_action_pressed(&"toggle_dev_console") and not event.is_echo():
		toggle()
		get_viewport().set_input_as_handled()
		return
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		KEY_UP:
			_recall(-1)
			get_viewport().set_input_as_handled()
		KEY_DOWN:
			_recall(1)
			get_viewport().set_input_as_handled()


func _recall(step: int) -> void:
	if _history.is_empty():
		return
	_history_index = clampi(_history_index + step, 0, _history.size())
	_entry.text = _history[_history_index] if _history_index < _history.size() else ""
	_entry.caret_column = _entry.text.length()


func _on_submitted(text: String) -> void:
	_entry.clear()
	text = text.strip_edges()
	if text == "":
		return
	if _history.is_empty() or _history[-1] != text:
		_history.append(text)
	_history_index = _history.size()
	print_line("> " + text, ECHO)
	command_submitted.emit(text)


func _build() -> void:
	var panel := PanelContainer.new()
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.75
	var style := StyleBoxFlat.new()
	style.bg_color = BACKGROUND
	style.border_color = Color("8e6cff")
	style.border_width_bottom = 2
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := Hud._make_label("DEV CONSOLE  ·  playtesting only  ·  ` or F2 to close", 12, Color("8e6cff"))
	box.add_child(title)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_size_override("normal_font_size", 14)
	_log.add_theme_color_override("default_color", TEXT)
	box.add_child(_log)
	_entry = LineEdit.new()
	_entry.placeholder_text = "/help"
	_entry.add_theme_font_size_override("font_size", 15)
	_entry.text_submitted.connect(_on_submitted)
	box.add_child(_entry)
