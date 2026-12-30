class_name RoomDresser
extends RefCounted

# Makes generated rooms look lived-in, using art from the two tilesheets the
# hand-made levels already use: floor styles, worn patches, a stone path to the
# exit, grates, coffins, torch posts, and crates/pots that can be broken.

const SHEET: Texture2D = preload("res://assets/tilesets/mainlevbuild.png")
const DECO: Texture2D = preload("res://assets/tilesets/decorative.png")
const BREAKABLE: Script = preload("res://effects/breakable.gd")
const TILE: int = 16

# First atlas column of each floor's stone colour: [plain, cracked] and the
# column of its 4x4 dirt patch.
const FLOOR_COLUMNS: Array = [[52, 55], [58, 61], [46, 49]]
const DIRT_COLUMNS: Array[int] = [52, 58, 46]
const ROW_SLABS: int = 13    # 2x3 big slabs (the path)
const ROW_COBBLE: int = 17
const ROW_BRICK: int = 20
const ROW_RUBBLE: int = 23
const ROW_DIRT: int = 26     # 4x4

# [whole, broken] regions in decorative.png
const CRATES: Array = [
	[Rect2(130, 75, 12, 21), Rect2(130, 97, 12, 15)],
	[Rect2(144, 71, 16, 25), Rect2(144, 97, 16, 15)],
]
const POTS: Array = [
	[Rect2(144, 124, 16, 20), Rect2(144, 147, 16, 13)],
	[Rect2(162, 128, 12, 16), Rect2(162, 147, 12, 13)],
	[Rect2(144, 172, 16, 20), Rect2(144, 195, 16, 13)],
	[Rect2(162, 176, 12, 16), Rect2(162, 195, 12, 13)],
]
const COFFINS: Array[Rect2] = [Rect2(5, 69, 37, 27), Rect2(5, 101, 37, 27), Rect2(5, 197, 37, 27)]
const TORCH_POST: Rect2 = Rect2(0, 16, 16, 48)
const CANDLES: Array[Rect2] = [Rect2(161, 19, 12, 12), Rect2(177, 19, 14, 12)]
const GRATE: Rect2 = Rect2(487, 202, 82, 79)

const PROP_TINT: Color = Color(2.0, 1.95, 2.0)

static var _floor_set: TileSet


# --- floor ---------------------------------------------------------------------

static func floor_tileset() -> TileSet:
	# Same sheet as the levels' floor, but with every floor style available.
	if _floor_set:
		return _floor_set
	var src := TileSetAtlasSource.new()
	src.texture = SHEET
	src.texture_region_size = Vector2i(TILE, TILE)
	for columns in FLOOR_COLUMNS:
		for col in columns:
			for dx in 2:
				for row in [ROW_SLABS, ROW_SLABS + 1, ROW_SLABS + 2, ROW_COBBLE, ROW_COBBLE + 1, ROW_BRICK, ROW_BRICK + 1, ROW_RUBBLE, ROW_RUBBLE + 1]:
					_ensure_tile(src, Vector2i(col + dx, row))
	for col in DIRT_COLUMNS:
		for dx in 4:
			for dy in 4:
				_ensure_tile(src, Vector2i(col + dx, ROW_DIRT + dy))
	_floor_set = TileSet.new()
	_floor_set.tile_size = Vector2i(TILE, TILE)
	_floor_set.add_source(src, 0)
	return _floor_set


static func _ensure_tile(src: TileSetAtlasSource, at: Vector2i) -> void:
	if not src.has_tile(at):
		src.create_tile(at)


static func paint_floor(l: TileMapLayer, rng: RandomNumberGenerator, w: int, h: int, floor_index: int, door_xs: Array[int], door_w: int) -> void:
	var f := clampi(floor_index - 1, 0, FLOOR_COLUMNS.size() - 1)
	var plain: int = FLOOR_COLUMNS[f][0]
	var cracked: int = FLOOR_COLUMNS[f][1]
	var row: int = ROW_COBBLE if rng.randf() < 0.5 else ROW_BRICK

	for y in range(0, h, 2):
		for x in range(0, w, 2):
			_stamp(l, Vector2i(x, y), Vector2i(cracked if rng.randf() < 0.14 else plain, row), Vector2i(2, 2))

	# Bigger worn areas: dirt showing through, with rubble around it.
	for i in rng.randi_range(4, 7):
		var at := Vector2i(rng.randi_range(1, w / 2 - 4) * 2, rng.randi_range(1, h / 2 - 4) * 2)
		_stamp(l, at, Vector2i(DIRT_COLUMNS[f], ROW_DIRT), Vector2i(4, 4))
		for j in rng.randi_range(2, 5):
			var near := at + Vector2i(rng.randi_range(-1, 2) * 2, rng.randi_range(-1, 2) * 2)
			if near.x >= 0 and near.y >= 0 and near.x < w - 1 and near.y < h - 1 and not Rect2i(at, Vector2i(4, 4)).has_point(near):
				_stamp(l, near, Vector2i(plain if rng.randf() < 0.5 else cracked, ROW_RUBBLE), Vector2i(2, 2))

	# A path of big slabs from the entrance to the exit, with a few missing.
	# With two exits it forks halfway up the room.
	var middle := w / 2 - door_w / 2
	var fork := h / 6 * 3
	for y in range(0, h - 2, 3):
		var spans: Array[Vector2i] = []
		if door_xs.size() == 1 or y > fork:
			spans.append(Vector2i(middle, middle + door_w))
		elif y == fork:
			spans.append(Vector2i(door_xs[0], door_xs[-1] + door_w))
		else:
			for d in door_xs:
				spans.append(Vector2i(d, d + door_w))
		for span in spans:
			for x in range(span.x, span.y, 2):
				if rng.randf() < 0.9:
					_stamp(l, Vector2i(x, y), Vector2i(plain if rng.randf() < 0.7 else cracked, ROW_SLABS), Vector2i(2, 3))


static func _stamp(l: TileMapLayer, at: Vector2i, atlas: Vector2i, size: Vector2i) -> void:
	for dx in size.x:
		for dy in size.y:
			l.set_cell(at + Vector2i(dx, dy), 0, atlas + Vector2i(dx, dy))


# --- props -----------------------------------------------------------------------

# Solid coffins, returned as tile rects so navigation and spawns avoid them.
static func pick_coffins(rng: RandomNumberGenerator, w: int, h: int, pillars: Array[Vector2i]) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for attempt in 20:
		if out.size() >= 2:
			break
		# Keep the middle (the path) and the edges clear.
		var left := rng.randf() < 0.5
		var x := rng.randi_range(5, w / 2 - 12) if left else rng.randi_range(w / 2 + 6, w - 11)
		var r := Rect2i(x / 2 * 2, rng.randi_range(6, h - 14) / 2 * 2, 6, 4)
		var ok := true
		for p in pillars:
			if r.grow(4).intersects(Rect2i(p, Vector2i(2, 4))):
				ok = false
		for other in out:
			if r.grow(6).intersects(other):
				ok = false
		if ok and rng.randf() < 0.6:
			out.append(r)
	return out


static func dress(parent: Node2D, rng: RandomNumberGenerator, w: int, h: int, coffins: Array[Rect2i], pillars: Array[Vector2i], door_xs: Array[int], door_w: int, clutter: int, centre: Rect2i) -> void:
	var root := Node2D.new()
	root.name = "Props"
	parent.add_child(root)
	_grates(root, rng, w, h, coffins + [centre], pillars)
	for r in coffins:
		_coffin(root, rng, r)
	_torch_posts(root, w, h, door_xs, door_w)
	_breakable_clusters(root, rng, w, h, door_xs, door_w, clutter)


static func _sprite(parent: Node, tex: Texture2D, region: Rect2, base: Vector2, scale: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.region_enabled = true
	s.region_rect = region
	s.centered = false
	s.scale = Vector2.ONE * scale
	s.self_modulate = PROP_TINT
	s.position = base - Vector2(region.size.x * 0.5, region.size.y) * scale
	parent.add_child(s)
	return s


static func _grates(root: Node2D, rng: RandomNumberGenerator, w: int, h: int, coffins: Array, pillars: Array[Vector2i]) -> void:
	# Only the big framed grate: the small one means "spike trap".
	for i in rng.randi_range(0, 2):
		var size := Vector2i(6, 6)
		var at := Rect2i(Vector2i(rng.randi_range(3, w - 10), rng.randi_range(4, h - 10)), size)
		var clear := true
		for c in coffins:
			if at.grow(1).intersects(c):
				clear = false
		for p in pillars:
			if at.grow(1).intersects(Rect2i(p, Vector2i(2, 4))):
				clear = false
		if clear:
			_sprite(root, SHEET, GRATE, Vector2(at.position.x + size.x * 0.5, at.end.y) * TILE, 1.0)


static func _coffin(root: Node2D, rng: RandomNumberGenerator, r: Rect2i) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(88, 40)
	shape.shape = box
	shape.position = Vector2(0, -24)
	body.add_child(shape)
	root.add_child(body)
	body.position = Vector2(r.position.x + r.size.x * 0.5, r.end.y) * TILE
	_sprite(body, DECO, COFFINS[rng.randi_range(0, COFFINS.size() - 1)], Vector2.ZERO, 2.4)
	if rng.randf() < 0.7:
		_sprite(body, DECO, CANDLES[rng.randi_range(0, CANDLES.size() - 1)], Vector2(rng.randf_range(-24, 24), 12), 2.0)
		Visuals.add_light(body, Vector2(0, 0), Visuals.CANDLE_COLOR, 120.0, 0.8, true)


static func _torch_posts(root: Node2D, w: int, h: int, door_xs: Array[int], door_w: int) -> void:
	# Pairs: beside the exit, and along both side walls.
	var spots: Array[Vector2] = [
		Vector2(1.6, h * 0.5), Vector2(w - 1.6, h * 0.5),
		Vector2(1.6, h - 2.0), Vector2(w - 1.6, h - 2.0),
	]
	for d in door_xs:
		spots.append(Vector2(d - 2.0, 3.4))
		spots.append(Vector2(d + door_w + 2.0, 3.4))
	for s in spots:
		var base := s * TILE
		_sprite(root, DECO, TORCH_POST, base, 1.7)
		_flame(root, base + Vector2(0, -58))
		Visuals.add_light(root, base + Vector2(0, -50), Color(1.0, 0.62, 0.3), 210.0, 1.0, true)


static func _flame(root: Node2D, at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.amount = 12
	p.lifetime = 0.55
	p.preprocess = 0.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 3.0
	p.direction = Vector2.UP
	p.spread = 14.0
	p.gravity = Vector2(0, -60)
	p.initial_velocity_min = 14.0
	p.initial_velocity_max = 30.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([Color(1.6, 1.4, 0.7, 1.0), Color(1.5, 0.65, 0.2, 0.9), Color(0.7, 0.15, 0.1, 0.0)])
	p.color_ramp = ramp
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = shrink
	root.add_child(p)


static func _breakable_clusters(root: Node2D, rng: RandomNumberGenerator, w: int, h: int, door_xs: Array[int], door_w: int, clutter: int) -> void:
	# Small piles against the walls, away from the exit and the entrance.
	var used: Array[Vector2] = []
	for i in rng.randi_range(clutter - 1, clutter + 1):
		var at := Vector2.ZERO
		match rng.randi_range(0, 3):
			0: at = Vector2(rng.randf_range(3, 5), rng.randf_range(4, h - 5))
			1: at = Vector2(rng.randf_range(w - 5, w - 3), rng.randf_range(4, h - 5))
			2: at = Vector2(rng.randf_range(5, w - 5), 3.0)
			3: at = Vector2(rng.randf_range(5, w - 5), h - 1.5)
		# Exits are at the top, the entrance is bottom middle.
		var keep_clear: Array[int] = [w / 2 - door_w / 2]
		if at.y < h * 0.5:
			keep_clear = door_xs
		if keep_clear.any(func(d: int) -> bool: return at.x > d - 7 and at.x < d + door_w + 7):
			continue
		if used.any(func(u: Vector2) -> bool: return u.distance_to(at) < 7.0):
			continue
		used.append(at)
		var pots := rng.randf() < 0.55
		for j in rng.randi_range(2, 4):
			var kinds: Array = POTS if pots else CRATES
			var kind: Array = kinds[rng.randi_range(0, kinds.size() - 1)]
			var b := StaticBody2D.new()
			b.set_script(BREAKABLE)
			b.whole = kind[0]
			b.broken = kind[1]
			b.tint = PROP_TINT
			b.break_sound = "break_pot" if pots else "break_wood"
			b.pixel_scale = 2.0
			b.position = (at + Vector2((j % 2) * 2.1 - 1.0, (j / 2) * 1.7)) * TILE
			root.add_child(b)
