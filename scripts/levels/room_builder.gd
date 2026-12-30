class_name RoomBuilder
extends RefCounted

# Builds a rectangular arena out of the same tiles the hand-made levels use.
# The tile recipe (which atlas tile goes on which edge/corner) was read from
# level_1_map.tscn, so generated rooms match the existing art.
#
# Coordinates: the walkable floor is tiles (0,0)..(W-1,H-1). Walls sit around
# it: left column x=-1, right column x=W, top edge y=-1 with a 4-row carved
# wall face above it, bottom edge y=H with a 3-row wall face below it.
# W and H are even so the 32px navigation tiles line up with 16px floor tiles.

const TILE: int = 16

const TS_WALLS: TileSet = preload("res://assets/tilesets/room_walls.tres")
const TS_BORDER: TileSet = preload("res://assets/tilesets/room_border.tres")
const TS_PILLARS: TileSet = preload("res://assets/tilesets/room_pillars.tres")
const TS_NAV: TileSet = preload("res://assets/tilesets/room_nav.tres")
const TS_CANDLES: TileSet = preload("res://assets/tilesets/room_candles.tres")
const TS_DOOR: TileSet = preload("res://assets/tilesets/room_door.tres")

# Per-floor colour tint (the hand-made levels all use the floor 1 tint).
const FLOOR_TINTS: Array[Color] = [
	Color(1.9, 2.05, 2.5),   # floor 1: cold blue
	Color(1.7, 2.25, 1.85),  # floor 2: damp green
	Color(2.5, 1.75, 1.6),   # floor 3: ember red
]

# Always a little bigger than the zoomed-in screen (1200 x 600 px), so the
# view never shows the void around a room.
const MIN_HALF_W: int = 37  # floor width = 2 * half, so 74..88 tiles
const MAX_HALF_W: int = 44
const MIN_HALF_H: int = 17  # 34..44 tiles
const MAX_HALF_H: int = 22

const FLOOR_BRIGHTNESS: Color = Color(2.0, 2.0, 2.05)

const DOOR_W: int = 4
const DOOR_SPREAD: int = 14  # two exits sit this many tiles left/right of the middle
const PILLAR_W: int = 2
const PILLAR_H: int = 4


# Returns a layout dictionary:
#   size: Vector2i floor size in tiles
#   pillars: Array[Vector2i] top-left tile of each pillar
#   player_start: Vector2 (local px)
#   door_rects: Array[Rect2] (local px) one area per exit, left to right
#   centre_spot: Vector2 (local px) middle of the room, kept clear if asked
#   door_layer: TileMapLayer (for lock/unlock tinting)
#   tint: Color
static func build(parent: Node2D, rng: RandomNumberGenerator, floor_index: int, door_count: int = 1, clear_centre: bool = false, clutter: int = 6) -> Dictionary:
	var w := rng.randi_range(MIN_HALF_W, MAX_HALF_W) * 2
	var h := rng.randi_range(MIN_HALF_H, MAX_HALF_H) * 2
	var tint: Color = FLOOR_TINTS[clampi(floor_index - 1, 0, FLOOR_TINTS.size() - 1)]

	# The floor art already has its own colour per floor; only brighten it.
	var floor_l := _layer(parent, "floor", RoomDresser.floor_tileset(), FLOOR_BRIGHTNESS)
	var walls := _layer(parent, "walls", TS_WALLS, tint)
	var border := _layer(parent, "border", TS_BORDER, tint)
	var pillars_l := _layer(parent, "pillars", TS_PILLARS, tint)
	var candles := _layer(parent, "candles", TS_CANDLES, tint)
	var door_l := _layer(parent, "door", TS_DOOR, tint)
	var nav := _layer(parent, "navigation", TS_NAV, Color.WHITE)
	nav.visible = false

	var middle_x := w / 2 - DOOR_W / 2
	var door_xs: Array[int] = [middle_x]
	if door_count > 1:
		door_xs = [middle_x - DOOR_SPREAD, middle_x + DOOR_SPREAD]
	RoomDresser.paint_floor(floor_l, rng, w, h, floor_index, door_xs, DOOR_W)
	_paint_walls(walls, border, w, h)
	for x in door_xs:
		_paint_door(door_l, x)
	_paint_candles(candles, rng, w, door_xs)

	var player_start := Vector2(w * TILE * 0.5, (h - 5) * TILE)
	var pillars := _pick_pillars(rng, w, h)
	var centre := Rect2i(w / 2 - 9, h / 2 - 9, 18, 18)
	if clear_centre:
		pillars = pillars.filter(func(p: Vector2i) -> bool: return not centre.intersects(Rect2i(p, Vector2i(PILLAR_W, PILLAR_H))))
	for p in pillars:
		_paint_pillar(pillars_l, p)
	var coffins := RoomDresser.pick_coffins(rng, w, h, pillars)
	if clear_centre:
		coffins = coffins.filter(func(r: Rect2i) -> bool: return not centre.intersects(r))
	_paint_nav(nav, w, h, pillars, coffins)
	RoomDresser.dress(parent, rng, w, h, coffins, pillars, door_xs, DOOR_W, clutter, centre if clear_centre else Rect2i())

	var door_rects: Array[Rect2] = []
	for x in door_xs:
		door_rects.append(Rect2(x * TILE, 0, DOOR_W * TILE, 3 * TILE))

	return {
		"size": Vector2i(w, h),
		"pillars": pillars,
		"blocks": coffins,
		# Walls included; what the camera may show.
		"camera_area": Rect2(-1 * TILE, -5 * TILE, (w + 3) * TILE, (h + 8) * TILE),
		"player_start": player_start,
		"door_rects": door_rects,
		"centre_spot": Vector2(w, h) * TILE * 0.5,
		"door_layer": door_l,
		"tint": tint,
	}


static func _layer(parent: Node2D, layer_name: String, ts: TileSet, tint: Color) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.name = layer_name
	l.tile_set = ts
	l.self_modulate = tint
	parent.add_child(l)
	return l



static func _paint_walls(walls: TileMapLayer, border: TileMapLayer, w: int, h: int) -> void:
	var left := -1
	var right := w
	var top := -1
	var bottom := h

	for x in range(left, right + 1):
		var i := x - left
		# Carved wall face above the top edge: trim, 3 face rows, trim.
		walls.set_cell(Vector2i(x, top - 4), 0, _trim_tile(x, left, right, 7))
		for k in 3:
			var face: Vector2i
			if x == left:
				face = Vector2i(4, 8 + k)
			elif x == left + 1:
				face = Vector2i(5, 8 + k)
			elif x == right:
				face = Vector2i(15, 8 + k)
			else:
				face = Vector2i(24 + posmod(i - 2, 4), 21 + k)
			walls.set_cell(Vector2i(x, top - 3 + k), 0, face)
		walls.set_cell(Vector2i(x, top), 0, _trim_tile(x, left, right, 11))

		# Collision edge along the top.
		var edge: Vector2i
		if x == left:
			edge = Vector2i(19, 1)
		elif x == right:
			edge = Vector2i(23, 1)
		elif x == right - 1:
			edge = Vector2i(22, 6)
		else:
			edge = Vector2i(20 + posmod(i - 1, 3), 1)
		border.set_cell(Vector2i(x, top), 0, edge)

		# Bottom collision edge and the wall face below it.
		var bottom_edge := Vector2i(19, 9) if x == right else Vector2i(11 + posmod(i, 5), 7)
		border.set_cell(Vector2i(x, bottom), 0, bottom_edge)
		for k in 3:
			walls.set_cell(Vector2i(x, bottom + k), 0, Vector2i(5 + posmod(i, 4), 31 + k))

	# Side collision columns.
	for y in h:
		border.set_cell(Vector2i(left, y), 0, Vector2i(19, 3 + posmod(y, 3)))
		border.set_cell(Vector2i(right, y), 0, Vector2i(23, 7) if y == 0 else Vector2i(23, 8))

	# Dark outer edge on the right, full height.
	for y in range(top - 4, bottom + 3):
		walls.set_cell(Vector2i(right + 1, y), 0, Vector2i(19, 25 + posmod(y - (top - 4), 3)))


static func _trim_tile(x: int, left: int, right: int, row: int) -> Vector2i:
	if x == left:
		return Vector2i(4, row)
	if x == right:
		return Vector2i(15, row)
	return Vector2i(5 + posmod(x - left - 1, 10), row)


static func _paint_door(l: TileMapLayer, door_x: int) -> void:
	# 4x6 arch set into the top wall, its lower half reaching onto the floor.
	for dx in DOOR_W:
		for dy in 6:
			l.set_cell(Vector2i(door_x + dx, -3 + dy), 0, Vector2i(55 + dx, 1 + dy))


static func _paint_candles(l: TileMapLayer, rng: RandomNumberGenerator, w: int, door_xs: Array[int]) -> void:
	var x := rng.randi_range(3, 8)
	while x < w - 3:
		if not door_xs.any(func(d: int) -> bool: return x >= d - 2 and x <= d + DOOR_W + 1):
			var style := 5 if rng.randf() < 0.5 else 6
			l.set_cell(Vector2i(x, -4), 0, Vector2i(style, 1))
			l.set_cell(Vector2i(x, -3), 0, Vector2i(style, 2))
		x += rng.randi_range(9, 16)


static func _pick_pillars(rng: RandomNumberGenerator, w: int, h: int) -> Array[Vector2i]:
	# A few symmetric layouts read as "designed"; empty rooms keep fights open.
	var out: Array[Vector2i] = []
	var cx := w / 2
	var cy := h / 2
	var layout := rng.randi_range(0, 6)
	match layout:
		0:
			pass  # open arena
		1:  # four corners
			var mx := _even(int(w * 0.22))
			var my := _even(int(h * 0.28))
			out = [Vector2i(mx, my), Vector2i(w - mx - PILLAR_W, my), Vector2i(mx, h - my - PILLAR_H), Vector2i(w - mx - PILLAR_W, h - my - PILLAR_H)]
		2:  # centre pair
			var off := _even(int(w * 0.16))
			out = [Vector2i(_even(cx - off - PILLAR_W), _even(cy - PILLAR_H / 2)), Vector2i(_even(cx + off), _even(cy - PILLAR_H / 2))]
		3:  # row across the middle
			for f in [0.25, 0.5, 0.75]:
				out.append(Vector2i(_even(int(w * f) - 1), _even(cy - PILLAR_H)))
		4:  # scattered
			var tries := 0
			while out.size() < 3 and tries < 40:
				tries += 1
				var p := Vector2i(_even(rng.randi_range(6, w - 8)), _even(rng.randi_range(6, h - 12)))
				var ok := true
				for q in out:
					if absi(q.x - p.x) < 10 and absi(q.y - p.y) < 8:
						ok = false
				if ok:
					out.append(p)
		5:  # colonnade: two rows of three
			for f in [0.22, 0.5, 0.78]:
				for g in [0.24, 0.62]:
					out.append(Vector2i(_even(int(w * f) - 1), _even(int(h * g))))
		6:  # diagonal
			for i in 4:
				out.append(Vector2i(_even(int(w * (0.2 + 0.19 * i))), _even(int(h * (0.22 + 0.14 * i)))))
	return out


static func _even(v: int) -> int:
	return v - posmod(v, 2)


static func _paint_pillar(l: TileMapLayer, top_left: Vector2i) -> void:
	for dx in PILLAR_W:
		for dy in PILLAR_H:
			l.set_cell(top_left + Vector2i(dx, dy), 1, Vector2i(37 + dx, 8 + dy))


static func _paint_nav(l: TileMapLayer, w: int, h: int, pillars: Array[Vector2i], coffins: Array[Rect2i]) -> void:
	# Block the pillar's nav cells plus a one-cell ring, so agents keep their
	# body radius clear of the pillar now that enemies collide with it.
	var blocked := {}
	for p in pillars:
		for ny in range(p.y / 2 - 1, (p.y + PILLAR_H) / 2 + 1):
			for nx in range(p.x / 2 - 1, (p.x + PILLAR_W) / 2 + 1):
				blocked[Vector2i(nx, ny)] = true
	for r in coffins:
		for ny in range(r.position.y / 2 - 1, r.end.y / 2 + 1):
			for nx in range(r.position.x / 2 - 1, r.end.x / 2 + 1):
				blocked[Vector2i(nx, ny)] = true
	for ny in h / 2:
		for nx in w / 2:
			if not blocked.has(Vector2i(nx, ny)):
				l.set_cell(Vector2i(nx, ny), 1, Vector2i(0, 0))


static func pillar_center(top_left: Vector2i) -> Vector2:
	return Vector2((top_left.x + PILLAR_W * 0.5) * TILE, (top_left.y + PILLAR_H * 0.5) * TILE)


# Generous bounds covering every enemy's collision body (origin at the feet;
# the Lizardman's circle reaches 52 px up).
const SPAWN_BODY: Rect2 = Rect2(-32, -64, 64, 72)


static func body_fits(px: Vector2, size: Vector2i, pillars: Array, blocks: Array = []) -> bool:
	var body := Rect2(px + SPAWN_BODY.position, SPAWN_BODY.size)
	var inner := Rect2(Vector2(2, 2) * TILE, (Vector2(size) - Vector2(4, 4)) * TILE)
	if not inner.encloses(body):
		return false
	for p in pillars:
		var pillar := Rect2(Vector2(p) * TILE, Vector2(PILLAR_W, PILLAR_H) * TILE).grow(8)
		if body.intersects(pillar):
			return false
	for b in blocks:
		if body.intersects(Rect2(Vector2(b.position) * TILE, Vector2(b.size) * TILE).grow(8)):
			return false
	return true


static func is_open_floor(px: Vector2, size: Vector2i, pillars: Array, margin_tiles: int = 3) -> bool:
	var t := Vector2i(floori(px.x / TILE), floori(px.y / TILE))
	if t.x < margin_tiles or t.y < margin_tiles or t.x >= size.x - margin_tiles or t.y >= size.y - margin_tiles:
		return false
	for p in pillars:
		if t.x >= p.x - 2 and t.x < p.x + PILLAR_W + 2 and t.y >= p.y - 2 and t.y < p.y + PILLAR_H + 2:
			return false
	return true
