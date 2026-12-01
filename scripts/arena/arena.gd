class_name Arena
extends Node2D
## Bounded rectangular combat arena. Builds wall colliders and draws placeholder
## cavern floor art. The play area spans Rect2(Vector2.ZERO, size).

const WALL_THICKNESS := 64.0
const TILE := 64.0
## Physics layer 1 "world".
const WORLD_LAYER := 1

const FLOOR_A := Color("1a1e28")
const FLOOR_B := Color("1d2230")
const CRACK := Color("141720")
const PEBBLE := Color("2a3040")
const MOSS := Color("262c40")
const WALL := Color("343a4f")
const WALL_TOP := Color("4a5370")
const WALL_EDGE := Color("0b0d12")

var size: Vector2 = Vector2(1600, 1000)
var _walls: Array[StaticBody2D] = []
var _decor: Array[Dictionary] = []


func build(p_size: Vector2, decor_seed: int = 1) -> void:
	size = p_size
	for wall in _walls:
		wall.queue_free()
	_walls.clear()
	var t := WALL_THICKNESS
	_add_wall(Rect2(-t, -t, size.x + 2.0 * t, t))  # top
	_add_wall(Rect2(-t, size.y, size.x + 2.0 * t, t))  # bottom
	_add_wall(Rect2(-t, 0.0, t, size.y))  # left
	_add_wall(Rect2(size.x, 0.0, t, size.y))  # right
	_generate_decor(decor_seed)
	queue_redraw()


func get_play_rect() -> Rect2:
	return Rect2(Vector2.ZERO, size)


func get_center() -> Vector2:
	return size * 0.5


## Play area plus walls; used for camera limits.
func get_outer_rect() -> Rect2:
	return get_play_rect().grow(WALL_THICKNESS)


func _add_wall(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.position = rect.get_center()
	body.add_child(collider)
	add_child(body)
	_walls.append(body)


func _generate_decor(decor_seed: int) -> void:
	_decor.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = decor_seed
	var count := int(size.x * size.y / 9000.0)
	for i in count:
		var pos := Vector2(rng.randf_range(16.0, size.x - 16.0), rng.randf_range(16.0, size.y - 16.0))
		var kind := rng.randi_range(0, 9)
		if kind <= 5:
			_decor.append({"type": "pebble", "pos": pos, "r": rng.randf_range(1.5, 4.0)})
		elif kind <= 8:
			var dir := Vector2.from_angle(rng.randf() * TAU)
			_decor.append({"type": "crack", "pos": pos, "dir": dir, "len": rng.randf_range(10.0, 26.0)})
		else:
			_decor.append({"type": "moss", "pos": pos, "r": rng.randf_range(6.0, 14.0)})


func _draw() -> void:
	var play := get_play_rect()
	draw_rect(play, FLOOR_A)
	var cols := ceili(size.x / TILE)
	var rows := ceili(size.y / TILE)
	for x in cols:
		for y in rows:
			if (x + y) % 2 == 0:
				draw_rect(Rect2(x * TILE, y * TILE, TILE, TILE).intersection(play), FLOOR_B)
	for d in _decor:
		match d["type"]:
			"pebble":
				draw_circle(d["pos"], d["r"], PEBBLE)
			"crack":
				var a: Vector2 = d["pos"]
				var dir: Vector2 = d["dir"]
				var length: float = d["len"]
				var mid := a + dir * length * 0.5 + dir.orthogonal() * 3.0
				draw_polyline(PackedVector2Array([a, mid, a + dir * length]), CRACK, 2.0)
			"moss":
				draw_circle(d["pos"], d["r"], Color(MOSS, 0.5))
	# Walls with a lighter inner lip so the boundary is obvious.
	var outer := get_outer_rect()
	var t := WALL_THICKNESS
	for rect: Rect2 in [
		Rect2(outer.position, Vector2(outer.size.x, t)),
		Rect2(Vector2(outer.position.x, size.y), Vector2(outer.size.x, t)),
		Rect2(Vector2(outer.position.x, 0.0), Vector2(t, size.y)),
		Rect2(Vector2(size.x, 0.0), Vector2(t, size.y)),
	]:
		draw_rect(rect, WALL)
	draw_rect(play.grow(6.0), WALL_TOP, false, 6.0)
	draw_rect(play, WALL_EDGE, false, 2.0)
	draw_rect(outer, WALL_EDGE, false, 4.0)
