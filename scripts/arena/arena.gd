class_name Arena
extends Node2D
## Bounded rectangular combat arena. Builds wall colliders and shows placeholder
## cavern floor art. The play area spans Rect2(Vector2.ZERO, size).
##
## The floor, decorations and walls are baked once into a single cached texture, so
## the whole background costs one draw call (drawn live it was ~250 per frame).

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

## Decorations use a fixed layout so the baked floor can be reused across runs.
const DECOR_SEED := 7

static var _floor_cache: Dictionary[Vector2, Texture2D] = {}

var size: Vector2 = Vector2(1600, 1000)
var _walls: Array[StaticBody2D] = []
var _floor_sprite: Sprite2D


func build(p_size: Vector2) -> void:
	size = p_size
	for wall in _walls:
		wall.queue_free()
	_walls.clear()
	var t := WALL_THICKNESS
	_add_wall(Rect2(-t, -t, size.x + 2.0 * t, t))  # top
	_add_wall(Rect2(-t, size.y, size.x + 2.0 * t, t))  # bottom
	_add_wall(Rect2(-t, 0.0, t, size.y))  # left
	_add_wall(Rect2(size.x, 0.0, t, size.y))  # right
	if _floor_sprite == null:
		_floor_sprite = Sprite2D.new()
		_floor_sprite.centered = false
		add_child(_floor_sprite)
	_floor_sprite.texture = floor_texture(size)
	_floor_sprite.position = get_outer_rect().position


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


## Cached baked floor for an arena of this size.
static func floor_texture(arena_size: Vector2) -> Texture2D:
	if not _floor_cache.has(arena_size):
		_floor_cache[arena_size] = ImageTexture.create_from_image(_paint_floor(arena_size))
	return _floor_cache[arena_size]


static func _paint_floor(arena_size: Vector2) -> Image:
	var t := WALL_THICKNESS
	var play := Rect2(Vector2.ZERO, arena_size)
	var outer := play.grow(t)
	var p := PlaceholderArt.Painter.new(Vector2i(outer.size), Vector2(t, t))
	p.rect(play, FLOOR_A)
	for x in ceili(arena_size.x / TILE):
		for y in ceili(arena_size.y / TILE):
			if (x + y) % 2 == 0:
				p.rect(Rect2(x * TILE, y * TILE, TILE, TILE).intersection(play), FLOOR_B)

	var rng := RandomNumberGenerator.new()
	rng.seed = DECOR_SEED
	for i in int(arena_size.x * arena_size.y / 9000.0):
		var pos := Vector2(rng.randf_range(16.0, arena_size.x - 16.0), rng.randf_range(16.0, arena_size.y - 16.0))
		var kind := rng.randi_range(0, 9)
		if kind <= 5:
			p.circle(pos, rng.randf_range(1.5, 4.0), PEBBLE)
		elif kind <= 8:
			var dir := Vector2.from_angle(rng.randf() * TAU)
			var length := rng.randf_range(10.0, 26.0)
			var mid := pos + dir * length * 0.5 + dir.orthogonal() * 3.0
			p.line(pos, mid, 2.0, CRACK)
			p.line(mid, pos + dir * length, 2.0, CRACK)
		else:
			p.circle(pos, rng.randf_range(6.0, 14.0), Color(MOSS, 0.5))

	# Walls, with a lighter inner lip so the boundary is obvious.
	p.rect(Rect2(outer.position, Vector2(outer.size.x, t)), WALL)
	p.rect(Rect2(Vector2(outer.position.x, arena_size.y), Vector2(outer.size.x, t)), WALL)
	p.rect(Rect2(Vector2(outer.position.x, 0.0), Vector2(t, arena_size.y)), WALL)
	p.rect(Rect2(Vector2(arena_size.x, 0.0), Vector2(t, arena_size.y)), WALL)
	_frame(p, play.grow(9.0), 6.0, WALL_TOP)
	_frame(p, play.grow(1.0), 2.0, WALL_EDGE)
	_frame(p, outer, 2.0, WALL_EDGE)
	return p.image


## Rectangle outline of `width` drawn inward from `area`'s edges.
static func _frame(p: PlaceholderArt.Painter, area: Rect2, width: float, color: Color) -> void:
	p.rect(Rect2(area.position, Vector2(area.size.x, width)), color)
	p.rect(Rect2(Vector2(area.position.x, area.end.y - width), Vector2(area.size.x, width)), color)
	p.rect(Rect2(area.position, Vector2(width, area.size.y)), color)
	p.rect(Rect2(Vector2(area.end.x - width, area.position.y), Vector2(width, area.size.y)), color)
