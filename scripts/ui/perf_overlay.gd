class_name PerfOverlay
extends CanvasLayer
## F3 performance readout (FPS, frame time, draw calls, enemies, nodes) so playtesters
## can report numbers from their own machine. Hidden by default.

const REFRESH := 0.25

var _label: Label
var _refresh_left: float = 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Hud._make_label("", 13, Color("7be07b"))
	_label.anchor_left = 1.0
	_label.anchor_right = 1.0
	_label.offset_left = -16.0
	_label.offset_right = -16.0
	_label.offset_top = 76.0
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_label)
	visible = "--perf-overlay" in OS.get_cmdline_user_args()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug_overlay"):
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = REFRESH
	var fps := Engine.get_frames_per_second()
	_label.text = "FPS %d  (%.1f ms)\ndraw calls %d\nenemies %d   nodes %d" % [
		fps, 1000.0 / maxf(fps, 1.0),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		get_tree().get_nodes_in_group(&"enemies").size(),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	]
