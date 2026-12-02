class_name PlaceholderArt
extends RefCounted
## Placeholder sprites, rasterized once on the CPU and cached as textures.
##
## Why: entities used to redraw themselves every frame with immediate-mode shapes,
## and each circle/polygon became its own draw call (~9 per goblin, ~200 for floor
## decorations; ~600 per frame late in a fight). WebGL draw calls are expensive, so
## the Web build slowed down as the horde grew. Sprite2D nodes sharing a texture are
## batched by the renderer into a handful of draw calls instead.

const PLAYER_BODY := Color("59d0ff")
const PLAYER_OUTLINE := Color("0b1a26")
const PLAYER_HAT := Color("8e6cff")
const PLAYER_HAT_BAND := Color("ffd54a")
const PLAYER_HURT := Color("ff5a5a")
const ENEMY_EYES := Color("ff4d4d")
const ORB_FILL := Color("ffd54a")
const ORB_OUTLINE := Color("7a5a00")

static var _cache: Dictionary[String, Texture2D] = {}


## Player facing right (flip_h for left). `hurt` gives the red hit-flash variant.
static func player(hurt: bool = false) -> Texture2D:
	return _cached("player:%s" % hurt, _paint_player.bind(hurt))


## Enemy sprite looking right (flip_h for left). `flash` gives the white hit variant.
## data.sprite_kind picks the silhouette: goblin, archer, brute or king.
static func enemy(data: EnemyData, flash: bool = false) -> Texture2D:
	var key := "enemy:%s:%s:%s:%s:%s" % [data.sprite_kind, data.body_color.to_html(), data.outline_color.to_html(), data.body_radius, flash]
	var painter: Callable
	match data.sprite_kind:
		&"archer":
			painter = _paint_archer.bind(data, flash)
		&"brute":
			painter = _paint_brute.bind(data, flash)
		&"king":
			painter = _paint_king.bind(data, flash)
		_:
			painter = _paint_enemy.bind(data, flash)
	return _cached(key, painter)


## Enemy projectile pointing along +x: &"arrow" or &"orb".
static func enemy_projectile(kind: StringName, radius: float) -> Texture2D:
	return _cached("enemy_projectile:%s:%s" % [kind, radius], _paint_enemy_projectile.bind(kind, radius))


static func xp_orb() -> Texture2D:
	return _cached("xp_orb", _paint_orb)


## Projectile pointing along +x.
static func bolt(color: Color, radius: float) -> Texture2D:
	return _cached("bolt:%s:%s" % [color.to_html(), radius], _paint_bolt.bind(color, radius))


static func _cached(key: String, painter: Callable) -> Texture2D:
	if not _cache.has(key):
		var canvas: Painter = painter.call()
		_cache[key] = ImageTexture.create_from_image(canvas.image)
	return _cache[key]


static func _paint_player(hurt: bool) -> Painter:
	var p := Painter.new(Vector2i(64, 64), Vector2(32, 34))
	p.ellipse(Vector2(0, 10), Vector2(12, 4.8), Color(0, 0, 0, 0.35))
	p.circle(Vector2.ZERO, 12.5, PLAYER_OUTLINE)
	p.circle(Vector2.ZERO, 11.0, PLAYER_HURT if hurt else PLAYER_BODY)
	p.circle(Vector2(-0.5, 1.0), 2.0, Color.WHITE)
	p.circle(Vector2(6.5, 1.0), 2.0, Color.WHITE)
	var hat := PackedVector2Array([Vector2(-11, -5), Vector2(11, -5), Vector2(7, -27)])
	p.polygon(hat, PLAYER_HAT)
	p.line(hat[0], hat[2], 1.5, PLAYER_OUTLINE)
	p.line(hat[2], hat[1], 1.5, PLAYER_OUTLINE)
	p.line(Vector2(-12, -5), Vector2(12, -5), 3.0, PLAYER_OUTLINE)
	p.line(Vector2(-8, -8), Vector2(8, -8), 2.0, PLAYER_HAT_BAND)
	return p


static func _paint_enemy(data: EnemyData, flash: bool) -> Painter:
	var r := data.body_radius
	var half := ceili(r * 1.5) + 4
	var p := Painter.new(Vector2i(half * 2, half * 2), Vector2(half, half))
	var body := Color.WHITE if flash else data.body_color
	p.ellipse(Vector2(0, r * 0.8), Vector2(r, r * 0.4), Color(0, 0, 0, 0.3))
	for side: float in [-1.0, 1.0]:
		var ear := PackedVector2Array([
			Vector2(side * r * 0.45, -r * 0.55),
			Vector2(side * r * 1.35, -r * 0.95),
			Vector2(side * r * 0.85, -r * 0.1),
		])
		p.polygon(ear, data.body_color.darkened(0.25))
		for i in 3:
			p.line(ear[i], ear[(i + 1) % 3], 1.5, data.outline_color)
	p.circle(Vector2.ZERO, r + 1.5, data.outline_color)
	p.circle(Vector2.ZERO, r, body)
	p.circle(Vector2(-2, 0), 2.2, ENEMY_EYES)
	p.circle(Vector2(6, 0), 2.2, ENEMY_EYES)
	return p


static func _paint_archer(data: EnemyData, flash: bool) -> Painter:
	var r := data.body_radius
	var half := ceili(r * 1.7) + 4
	var p := Painter.new(Vector2i(half * 2, half * 2), Vector2(half, half))
	var body := Color.WHITE if flash else data.body_color
	var hood := Color("6b4a2b")
	p.ellipse(Vector2(0, r * 0.8), Vector2(r, r * 0.4), Color(0, 0, 0, 0.3))
	# Bow on the facing side, with its string.
	var bow := PackedVector2Array()
	for i in 9:
		var angle := deg_to_rad(-70.0 + 140.0 * i / 8.0)
		bow.append(Vector2(cos(angle) * (r + 5.0), sin(angle) * (r + 5.0)) + Vector2(2, 0))
	for i in bow.size() - 1:
		p.line(bow[i], bow[i + 1], 2.5, Color("8a5a2b"))
	p.line(bow[0], bow[bow.size() - 1], 1.0, Color("e8dcc0"))
	p.circle(Vector2.ZERO, r + 1.5, data.outline_color)
	p.circle(Vector2.ZERO, r, body)
	# Hood: a pointed cowl over the top of the head.
	var cowl := PackedVector2Array([Vector2(-r * 1.05, -r * 0.05), Vector2(-r * 0.75, -r * 0.85),
		Vector2(-r * 0.1, -r * 1.45), Vector2(r * 0.75, -r * 0.85), Vector2(r * 1.05, -r * 0.05), Vector2(0, -r * 0.35)])
	p.polygon(cowl, hood)
	for i in cowl.size():
		p.line(cowl[i], cowl[(i + 1) % cowl.size()], 1.5, data.outline_color)
	p.circle(Vector2(-1, 1), 2.0, Color("ffd54a"))
	p.circle(Vector2(5, 1), 2.0, Color("ffd54a"))
	return p


static func _paint_brute(data: EnemyData, flash: bool) -> Painter:
	var r := data.body_radius
	var half := ceili(r * 1.45) + 4
	var p := Painter.new(Vector2i(half * 2, half * 2), Vector2(half, half))
	var body := Color.WHITE if flash else data.body_color
	p.ellipse(Vector2(0, r * 0.8), Vector2(r * 1.05, r * 0.42), Color(0, 0, 0, 0.35))
	for side: float in [-1.0, 1.0]:
		var ear := PackedVector2Array([Vector2(side * r * 0.55, -r * 0.6), Vector2(side * r * 1.15, -r * 0.85), Vector2(side * r * 0.85, -r * 0.25)])
		p.polygon(ear, data.body_color.darkened(0.3))
	p.circle(Vector2.ZERO, r + 2.0, data.outline_color)
	p.circle(Vector2.ZERO, r, body)
	# Heavy brow, small angry eyes and tusks.
	p.polygon(PackedVector2Array([Vector2(-r * 0.75, -r * 0.35), Vector2(r * 0.95, -r * 0.35), Vector2(r * 0.8, -r * 0.05), Vector2(-r * 0.6, -r * 0.05)]), data.outline_color)
	p.circle(Vector2(-2, 1), 2.4, ENEMY_EYES)
	p.circle(Vector2(8, 1), 2.4, ENEMY_EYES)
	for x: float in [-3.0, 9.0]:
		p.polygon(PackedVector2Array([Vector2(x - 3, r * 0.55), Vector2(x, r * 0.15), Vector2(x + 3, r * 0.55)]), Color("f2ead8"))
	return p


static func _paint_king(data: EnemyData, flash: bool) -> Painter:
	var r := data.body_radius
	var half := ceili(r * 1.6) + 4
	var p := Painter.new(Vector2i(half * 2, half * 2), Vector2(half, half + 4))
	var body := Color.WHITE if flash else data.body_color
	var gold := Color("ffcf4a")
	p.ellipse(Vector2(0, r * 0.85), Vector2(r * 1.1, r * 0.42), Color(0, 0, 0, 0.35))
	# Royal cape behind the body.
	p.ellipse(Vector2(0, r * 0.25), Vector2(r * 1.25, r * 0.95), data.outline_color)
	p.ellipse(Vector2(0, r * 0.25), Vector2(r * 1.18, r * 0.88), Color("8a1f2b"))
	for side: float in [-1.0, 1.0]:
		var ear := PackedVector2Array([Vector2(side * r * 0.5, -r * 0.45), Vector2(side * r * 1.4, -r * 0.8), Vector2(side * r * 0.85, -r * 0.05)])
		p.polygon(ear, data.body_color.darkened(0.25))
	p.circle(Vector2.ZERO, r + 2.0, data.outline_color)
	p.circle(Vector2.ZERO, r, body)
	# Crown with three points and gems.
	var crown := PackedVector2Array([Vector2(-r * 0.62, -r * 0.55), Vector2(-r * 0.66, -r * 1.2), Vector2(-r * 0.3, -r * 0.85),
		Vector2(0, -r * 1.35), Vector2(r * 0.3, -r * 0.85), Vector2(r * 0.66, -r * 1.2), Vector2(r * 0.62, -r * 0.55)])
	p.polygon(crown, gold)
	for i in crown.size():
		p.line(crown[i], crown[(i + 1) % crown.size()], 1.5, data.outline_color)
	p.circle(Vector2(0, -r * 0.75), 2.5, Color("ff4d6d"))
	p.circle(Vector2(-r * 0.4, -r * 0.68), 2.0, Color("59d0ff"))
	p.circle(Vector2(r * 0.4, -r * 0.68), 2.0, Color("59d0ff"))
	p.circle(Vector2(-3, 2), 3.2, gold)
	p.circle(Vector2(9, 2), 3.2, gold)
	p.circle(Vector2(-2, 2), 1.5, Color("b3261e"))
	p.circle(Vector2(10, 2), 1.5, Color("b3261e"))
	return p


static func _paint_enemy_projectile(kind: StringName, radius: float) -> Painter:
	if kind == &"orb":
		var half_orb := ceili(radius + 5.0)
		var o := Painter.new(Vector2i(half_orb * 2, half_orb * 2), Vector2(half_orb, half_orb))
		o.circle(Vector2.ZERO, radius + 3.0, Color("ff4fa3", 0.4))
		o.circle(Vector2.ZERO, radius, Color("ff4fa3"))
		o.circle(Vector2.ZERO, radius * 0.45, Color("ffe0f0"))
		return o
	# Arrow with an orange glow so it reads on the dark floor.
	var p := Painter.new(Vector2i(36, 14), Vector2(22, 7))
	p.line(Vector2(-16, 0), Vector2(10, 0), 5.0, Color("ff8a3d", 0.35))
	p.line(Vector2(-14, 0), Vector2(4, 0), 2.0, Color("c9a06a"))
	p.polygon(PackedVector2Array([Vector2(3, -4), Vector2(11, 0), Vector2(3, 4)]), Color("ff5a3d"))
	p.line(Vector2(-15, -3), Vector2(-11, 0), 1.5, Color("f2ead8"))
	p.line(Vector2(-15, 3), Vector2(-11, 0), 1.5, Color("f2ead8"))
	return p


static func _paint_orb() -> Painter:
	var p := Painter.new(Vector2i(16, 16), Vector2(8, 8))
	var diamond := PackedVector2Array([Vector2(0, -6), Vector2(6, 0), Vector2(0, 6), Vector2(-6, 0)])
	p.polygon(diamond, ORB_FILL)
	for i in 4:
		p.line(diamond[i], diamond[(i + 1) % 4], 1.5, ORB_OUTLINE)
	p.circle(Vector2(-1.5, -1.5), 1.2, Color.WHITE)
	return p


static func _paint_bolt(color: Color, radius: float) -> Painter:
	var tail := radius * 4.0
	var half_w := ceili(tail + radius + 3.0)
	var half_h := ceili(radius + 3.0)
	var p := Painter.new(Vector2i(half_w * 2, half_h * 2), Vector2(half_w, half_h))
	p.line(Vector2(-tail, 0), Vector2.ZERO, radius * 1.2, Color(color, 0.45))
	p.circle(Vector2.ZERO, radius + 1.5, Color(color, 0.6))
	p.circle(Vector2.ZERO, radius * 0.6, Color.WHITE)
	return p


## Minimal software rasterizer for placeholder art. Coordinates are relative to
## `origin` (the pixel that becomes the sprite's centre); colours alpha-blend.
class Painter:
	var image: Image
	var origin: Vector2

	func _init(size: Vector2i, p_origin: Vector2) -> void:
		image = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		origin = p_origin

	func circle(center: Vector2, radius: float, color: Color) -> void:
		ellipse(center, Vector2(radius, radius), color)

	func ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
		var c := center + origin
		var box := _clip(Rect2(c - radii, radii * 2.0))
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var d := (Vector2(x + 0.5, y + 0.5) - c) / radii
				if d.length_squared() <= 1.0:
					_blend(x, y, color)

	func polygon(points: PackedVector2Array, color: Color) -> void:
		var pts := PackedVector2Array()
		for point in points:
			pts.append(point + origin)
		var bounds := Rect2(pts[0], Vector2.ZERO)
		for point in pts:
			bounds = bounds.expand(point)
		var box := _clip(bounds)
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
					_blend(x, y, color)

	## Thick line built from overlapping square stamps (cheap, pixel-art friendly).
	func line(a: Vector2, b: Vector2, width: float, color: Color) -> void:
		var steps := maxi(ceili(a.distance_to(b) * 2.0), 1)
		var half := maxf(width * 0.5, 0.5)
		var touched := {}
		for i in steps + 1:
			var point := a.lerp(b, float(i) / steps) + origin
			var box := _clip(Rect2(point - Vector2(half, half), Vector2(half, half) * 2.0))
			for y in range(box.position.y, box.end.y):
				for x in range(box.position.x, box.end.x):
					var key := y * 65536 + x
					if not touched.has(key):  # blend each pixel once per line
						touched[key] = true
						_blend(x, y, color)

	## Axis-aligned rectangle; opaque colours use the fast native fill.
	func rect(area: Rect2, color: Color) -> void:
		var shifted := Rect2(area.position + origin, area.size)
		if color.a >= 1.0:
			image.fill_rect(Rect2i(shifted.position.round(), shifted.size.round()), color)
			return
		var box := _clip(shifted)
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				_blend(x, y, color)

	func _clip(area: Rect2) -> Rect2i:
		var from := Vector2i(maxi(floori(area.position.x), 0), maxi(floori(area.position.y), 0))
		var to := Vector2i(mini(ceili(area.end.x), image.get_width()), mini(ceili(area.end.y), image.get_height()))
		return Rect2i(from, (to - from).max(Vector2i.ZERO))

	func _blend(x: int, y: int, color: Color) -> void:
		if color.a >= 1.0:
			image.set_pixel(x, y, color)
		else:
			image.set_pixel(x, y, image.get_pixel(x, y).blend(color))
