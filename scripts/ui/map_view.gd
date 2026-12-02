class_name MapView
extends Control
## Draws the dungeon map (entrance at the bottom, boss at the top): completed path,
## current node, selectable nodes (pulsing), and nodes no longer reachable (faded).
## Hovering shows a preview; clicking a highlighted node chooses it.

signal node_chosen(id: int)
signal hovered_changed(id: int)

const RADIUS := 17.0
const COLORS := {
	MapNode.Type.COMBAT: Color("e0574c"), MapNode.Type.ELITE: Color("ff8a2a"), MapNode.Type.TREASURE: Color("ffcf4a"),
	MapNode.Type.EVENT: Color("b66bff"), MapNode.Type.MERCHANT: Color("6be08a"), MapNode.Type.REST: Color("59b8ff"),
	MapNode.Type.EXTRACTION: Color("3fe0d0"), MapNode.Type.BOSS: Color("ff3d5a"),
}

var run: RunState:
	set(value):
		run = value
		queue_redraw()
var hovered: int = -1
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()  # pulse on selectable nodes (a few dozen primitives)


func node_position(n: MapNode) -> Vector2:
	var area := Rect2(Vector2(40, 36), size - Vector2(80, 88))  # room for labels under the bottom row
	var rows := maxi(run.map.row_count() - 1, 1)
	return Vector2(area.position.x + n.x * area.size.x, area.end.y - area.size.y * n.row / rows)


func _reachable() -> Dictionary:
	var reach := {}
	var frontier: Array = Array(run.available_nodes())
	if run.current_node >= 0:
		reach[run.current_node] = true
	while not frontier.is_empty():
		var id: int = frontier.pop_back()
		if reach.has(id):
			continue
		reach[id] = true
		frontier.append_array(Array(run.map.node(id).next))
	return reach


func _gui_input(event: InputEvent) -> void:
	if run == null:
		return
	if event is InputEventMouseMotion:
		var found := -1
		for n in run.map.nodes:
			if node_position(n).distance_to(event.position) <= RADIUS + 8.0:
				found = n.id
		if found != hovered:
			hovered = found
			hovered_changed.emit(found)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hovered >= 0 and run.can_select(hovered):
			node_chosen.emit(hovered)
			accept_event()


func _draw() -> void:
	if run == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.09, 0.92))
	draw_rect(Rect2(Vector2.ZERO, size), Color("2a2f45"), false, 2.0)
	var reach := _reachable()
	var available := run.available_nodes()
	var visited := {}
	for id in run.visited:
		visited[id] = true
	for n in run.map.nodes:
		for nxt in n.next:
			var walked := visited.has(n.id) and visited.has(nxt)
			var open := n.id == run.current_node and nxt in available
			var color := Color(1, 1, 1, 0.12)
			if walked:
				color = Color("c9b8ff", 0.9)
			elif open:
				color = Color(1, 1, 1, 0.7)
			elif reach.has(n.id) and reach.has(nxt):
				color = Color(1, 1, 1, 0.3)
			draw_line(node_position(n), node_position(run.map.node(nxt)), color, 3.0 if walked or open else 2.0)
	var font := get_theme_default_font()
	for n in run.map.nodes:
		var p := node_position(n)
		var color: Color = COLORS[n.type]
		var alpha := 1.0 if reach.has(n.id) or visited.has(n.id) else 0.3
		var radius := RADIUS * (1.5 if n.type == MapNode.Type.BOSS else 1.0)
		if n.id in available:
			var pulse := 0.5 + 0.5 * sin(_time * 5.0)
			draw_arc(p, radius + 6.0 + 3.0 * pulse, 0.0, TAU, 32, Color(1, 1, 1, 0.5 + 0.4 * pulse), 2.5)
		if n.id == hovered:
			draw_circle(p, radius + 5.0, Color(1, 1, 1, 0.18))
		_draw_icon(n, p, radius, Color(color, alpha), visited.has(n.id))
		if n.id == run.current_node:
			draw_arc(p, radius + 4.0, 0.0, TAU, 32, Color.WHITE, 3.0)
		var label := n.type_name()
		draw_string(font, p + Vector2(-40, radius + 15.0), label, HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color(1, 1, 1, 0.75 * alpha))


func _draw_icon(n: MapNode, p: Vector2, r: float, color: Color, done: bool) -> void:
	var dark := Color(0.04, 0.05, 0.08, color.a)
	var fill := color.darkened(0.55) if done else color
	match n.type:
		MapNode.Type.TREASURE:
			draw_rect(Rect2(p - Vector2(r, r * 0.75), Vector2(r * 2.0, r * 1.5)), fill)
			draw_line(p + Vector2(-r, -r * 0.2), p + Vector2(r, -r * 0.2), dark, 3.0)
			draw_rect(Rect2(p - Vector2(3, 5), Vector2(6, 8)), dark)
		MapNode.Type.REST:
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8)]), fill)
			draw_circle(p + Vector2(0, r * 0.25), r * 0.3, Color("ffb14a", color.a))
		MapNode.Type.ELITE:
			for side: float in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([p + Vector2(side * r * 0.4, -r * 0.6), p + Vector2(side * r * 1.1, -r * 1.3), p + Vector2(side * r * 0.9, -r * 0.1)]), fill)
			draw_circle(p, r, fill)
			draw_line(p + Vector2(-r * 0.5, -r * 0.5), p + Vector2(r * 0.5, r * 0.5), dark, 3.0)
			draw_line(p + Vector2(r * 0.5, -r * 0.5), p + Vector2(-r * 0.5, r * 0.5), dark, 3.0)
		MapNode.Type.BOSS:
			draw_circle(p, r, fill)
			var crown := PackedVector2Array([p + Vector2(-r * 0.7, r * 0.2), p + Vector2(-r * 0.7, -r * 0.6), p + Vector2(-r * 0.3, -r * 0.2),
				p + Vector2(0, -r * 0.75), p + Vector2(r * 0.3, -r * 0.2), p + Vector2(r * 0.7, -r * 0.6), p + Vector2(r * 0.7, r * 0.2)])
			draw_colored_polygon(crown, Color("ffcf4a", color.a))
		_:
			draw_circle(p, r, fill)
			var glyph: String = {MapNode.Type.COMBAT: "X", MapNode.Type.EVENT: "?", MapNode.Type.MERCHANT: "$", MapNode.Type.EXTRACTION: "^"}.get(n.type, "")
			draw_string(get_theme_default_font(), p + Vector2(-r, 7), glyph, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 20, dark)
	if done:
		draw_line(p + Vector2(-6, 0), p + Vector2(-1, 5), Color.WHITE, 3.0)
		draw_line(p + Vector2(-1, 5), p + Vector2(7, -5), Color.WHITE, 3.0)
