extends SceneTree

# Tool (run once): cut frames out of "knight in a cage.png" and remove the
# checkerboard that is painted into that image, by flood-filling from each
# frame's border plus a pass for enclosed checker pockets (between cage bars).
# Output: assets/sprites/story/knight_cage_{0,3,7}.png
# Run: godot --headless --path . --script res://tools/cut_story_frames.gd

const FRAME := Vector2i(352, 384)

func _is_bg(c: Color) -> bool:
	if c.a < 0.1:
		return true
	return c.s < 0.09 and c.v > 0.66

func _initialize() -> void:
	var sheet := (load("res://assets/sprites/knight in a cage.png") as Texture2D).get_image()
	sheet.convert(Image.FORMAT_RGBA8)
	for idx in [0, 3, 7]:
		var origin := Vector2i((idx % 4) * FRAME.x, (idx / 4) * FRAME.y)
		var img := Image.create(FRAME.x - 12, FRAME.y - 12, false, Image.FORMAT_RGBA8)
		img.blit_rect(sheet, Rect2i(origin + Vector2i(6, 6), FRAME - Vector2i(12, 12)), Vector2i.ZERO)
		var w := img.get_width()
		var h := img.get_height()
		var seen := PackedByteArray()
		seen.resize(w * h)
		var stack: Array[Vector2i] = []
		for x in w:
			stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, h - 1))
		for y in h:
			stack.append(Vector2i(0, y)); stack.append(Vector2i(w - 1, y))
		var cleared := 0
		while not stack.is_empty():
			var p: Vector2i = stack.pop_back()
			if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
				continue
			var i := p.y * w + p.x
			if seen[i] == 1:
				continue
			seen[i] = 1
			if not _is_bg(img.get_pixelv(p)):
				continue
			img.set_pixelv(p, Color(0, 0, 0, 0))
			cleared += 1
			stack.append(p + Vector2i.RIGHT); stack.append(p + Vector2i.LEFT)
			stack.append(p + Vector2i.DOWN); stack.append(p + Vector2i.UP)
		# Pass 2: enclosed checker pockets (e.g. between cage bars). Only clear a
		# light component if it really is checkerboard: lots of pure white AND
		# lots of the #bbbbbb grey. Armour shading never has that mix.
		var comp_seen := PackedByteArray()
		comp_seen.resize(w * h)
		for sy in h:
			for sx in w:
				var si := sy * w + sx
				if comp_seen[si] == 1:
					continue
				var c0 := img.get_pixel(sx, sy)
				if c0.a < 0.1 or not _is_bg(c0):
					continue
				var comp: Array[Vector2i] = []
				var whites := 0
				var greys := 0
				var st: Array[Vector2i] = [Vector2i(sx, sy)]
				while not st.is_empty():
					var q: Vector2i = st.pop_back()
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
						continue
					var qi := q.y * w + q.x
					if comp_seen[qi] == 1:
						continue
					var qc := img.get_pixelv(q)
					if qc.a < 0.1 or not _is_bg(qc):
						continue
					comp_seen[qi] = 1
					comp.append(q)
					if qc.v > 0.96:
						whites += 1
					elif absf(qc.v - 0.733) < 0.03:
						greys += 1
					st.append(q + Vector2i.RIGHT); st.append(q + Vector2i.LEFT)
					st.append(q + Vector2i.DOWN); st.append(q + Vector2i.UP)
				var n := comp.size()
				if n >= 12 and whites > n * 0.12 and greys > n * 0.1:
					for q in comp:
						img.set_pixelv(q, Color(0, 0, 0, 0))
					cleared += n
		var out := "res://assets/sprites/story/knight_cage_%d.png" % idx
		img.save_png(ProjectSettings.globalize_path(out))
		print("frame ", idx, " cleared ", cleared, " of ", w * h, " -> ", out)
	quit()
