extends CanvasLayer

# Story slideshow: a picture (optional) and a line of text per slide, typed
# out letter by letter. Click / Space / Enter / A advances (finishing the line
# first if it is still typing); Esc / B / Start skips the whole sequence.
# Runs while the tree is paused, so it can play over a finished level.

signal finished()

const FONT: FontFile = preload("res://UI/PirataOne-Regular.ttf")
const CHARS_PER_SEC: float = 38.0

var slides: Array[Dictionary] = []  # [{ "image": Texture2D or null, "text": String }]

var _index: int = -1
var _picture: TextureRect
var _text: Label
var _hint: Label
var _typing: float = 0.0
var _done: bool = false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.015, 0.03, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_picture = TextureRect.new()
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.offset_bottom = -230
	_picture.offset_top = 40
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_picture)

	_text = Label.new()
	_text.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_text.offset_top = -210
	_text.offset_bottom = -70
	_text.offset_left = 160
	_text.offset_right = -160
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_override("font", FONT)
	_text.add_theme_font_size_override("font_size", 46)
	_text.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8))
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 8)
	add_child(_text)

	_hint = Label.new()
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -520
	_hint.offset_top = -56
	_hint.offset_right = -30
	_hint.offset_bottom = -16
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.text = "Click / Space to continue  ·  Esc to skip"
	_hint.add_theme_font_override("font", FONT)
	_hint.add_theme_font_size_override("font_size", 24)
	_hint.add_theme_color_override("font_color", Color(0.6, 0.58, 0.55))
	add_child(_hint)

	_next()


func _process(delta: float) -> void:
	if _done or _index < 0:
		return
	if _text.visible_ratio < 1.0:
		_typing += delta * CHARS_PER_SEC
		var total := maxi(_text.text.length(), 1)
		_text.visible_ratio = clampf(_typing / total, 0.0, 1.0)


func _input(event: InputEvent) -> void:
	if _done:
		# Still fading out: swallow input so it can't reach the pause menu or
		# a focused main-menu button underneath.
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	var skip: bool = event.is_action_pressed("ui_cancel") or event.is_action_pressed("escape") \
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B)
	if skip:
		get_viewport().set_input_as_handled()
		_finish()
		return
	var advance: bool = event.is_action_pressed("ui_accept") or event.is_action_pressed("attack") \
		or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE)
	if advance:
		get_viewport().set_input_as_handled()
		if _text.visible_ratio < 1.0:
			_text.visible_ratio = 1.0  # finish the line first
		else:
			_next()


func _next() -> void:
	_index += 1
	if _index >= slides.size():
		_finish()
		return
	var slide := slides[_index]
	_picture.texture = slide.get("image")
	_text.text = slide.get("text", "")
	_text.visible_ratio = 0.0
	_typing = 0.0
	# Fade the picture in for each slide.
	_picture.modulate.a = 0.0
	create_tween().tween_property(_picture, "modulate:a", 1.0, 0.6)


func _finish() -> void:
	if _done:
		return
	_done = true
	var fade := create_tween()
	for child in get_children():
		if child is CanvasItem:
			fade.parallel().tween_property(child, "modulate:a", 0.0, 0.35)
	fade.finished.connect(func() -> void:
		finished.emit()
		queue_free())


static func intro_slides() -> Array[Dictionary]:
	# Frames cut from "knight in a cage.png" by tools/cut_story_frames.gd.
	return [
		{"image": load("res://assets/sprites/story/knight_cage_0.png"), "text": "I was the King's champion. The Warden called it treason."},
		{"image": load("res://assets/sprites/story/knight_cage_3.png"), "text": "They threw me into the Pit: three floors of cells and halls, and things that never see the sun."},
		{"image": load("res://assets/sprites/story/knight_cage_7.png"), "text": "Nobody climbs out of the Pit. Nobody has wanted it badly enough."},
		{"image": null, "text": "Find a way out."},
	]


static func ending_slides() -> Array[Dictionary]:
	return [
		{"image": null, "text": "The last door gives way. Cold air. Stars."},
		{"image": null, "text": "Somewhere above, the Warden is sleeping. Not for long."},
		{"image": null, "text": "You are free."},
	]
