extends CanvasLayer

# "Choose 1 of 3" upgrade screen shown after each cleared room. Built in code
# (no .tscn) so card count and layout follow RunState settings. Runs while the
# tree is paused; the caller pauses before adding it and unpauses on `closed`.
# Input: click a card, 1/2/3 keys, or d-pad/stick + A. R or the button rerolls.

signal closed(upgrade: UpgradeData)

const FONT: FontFile = preload("res://UI/PirataOne-Regular.ttf")
const CARD_SIZE: Vector2 = Vector2(320, 380)

var _choices: Array[UpgradeData] = []
var _rerolls_left: int = RunState.rerolls_per_pick
var _cards_box: HBoxContainer
var _reroll_button: Button
var _done: bool = false
var _root: Control           # everything, so the whole screen can fade
var _title_labels: Array[Label] = []
var _input_ready: bool = false  # ignore clicks carried over from combat

const INTRO_FADE: float = 0.22
const CARD_STAGGER: float = 0.08
const INPUT_DELAY: float = 0.35
var _min_rarity: int = UpgradeData.Rarity.COMMON
var _bonus: bool = false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Mini-boss reward: this pick offers only rare and legendary upgrades,
	# unless those are all taken, in which case it falls back to a normal pick.
	_bonus = RunState.bonus_pick
	RunState.bonus_pick = false
	if _bonus:
		_min_rarity = UpgradeData.Rarity.RARE
		if RunState.roll_choices(1, [], _min_rarity).is_empty():
			_min_rarity = UpgradeData.Rarity.COMMON
	_build_frame()
	_choices = RunState.roll_choices(RunState.CHOICES_PER_PICK, [], _min_rarity)
	if _choices.is_empty():
		# Every upgrade is maxed out: nothing to pick.
		_finish.call_deferred(null)
		return
	_build_cards()
	_play_intro()


func _build_frame() -> void:
	# CanvasLayer has no modulate, so a full-screen root Control carries the fade.
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)

	# The "Room cleared!" banner already played, so lead with the choice.
	if _bonus and _min_rarity >= UpgradeData.Rarity.RARE:
		_title_labels.append(_label("Choose a rare reward", 64, Color(1.0, 0.7, 0.2)))
		_title_labels.append(_label("Rare and legendary only", 30, Color(0.4, 0.75, 1.0)))
	else:
		# (A bonus pick with every rare already owned falls back to normal cards.)
		_title_labels.append(_label("Choose an upgrade", 64, Color(1.0, 0.85, 0.55)))
		_title_labels.append(_label(RunState.room_label(), 30, Color(0.8, 0.8, 0.78)))
	for l in _title_labels:
		column.add_child(l)

	_cards_box = HBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 32)
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_cards_box)

	_reroll_button = Button.new()
	_reroll_button.add_theme_font_override("font", FONT)
	_reroll_button.add_theme_font_size_override("font_size", 30)
	_reroll_button.custom_minimum_size = Vector2(260, 56)
	_reroll_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reroll_button.pressed.connect(_reroll)
	column.add_child(_reroll_button)
	_update_reroll_text()


func _build_cards() -> void:
	for child in _cards_box.get_children():
		child.queue_free()
	for i in _choices.size():
		var card := _make_card(_choices[i], i)
		card.modulate.a = 0.0  # revealed by _animate_cards_in
		_cards_box.add_child(card)
	# No UIFocus tint here: it would override the cards' fade-in. Cards show
	# focus with their own border style and the hover grow.
	_focus_first_card.call_deferred()


func _play_intro() -> void:
	var t := create_tween()
	t.tween_property(_root, "modulate:a", 1.0, INTRO_FADE)
	# Title drops in.
	for i in _title_labels.size():
		var l := _title_labels[i]
		l.modulate.a = 0.0
		var lt := create_tween()
		lt.tween_interval(0.05 + i * 0.06)
		lt.tween_property(l, "modulate:a", 1.0, 0.2)
	_animate_cards_in(0.12)
	get_tree().create_timer(INPUT_DELAY, true, false, true).timeout.connect(func() -> void: _input_ready = true)


func _animate_cards_in(start_delay: float) -> void:
	# Wait one frame so the HBox has laid the cards out, then slide each one
	# up from below with a small bounce, staggered left to right.
	await get_tree().process_frame
	var cards := _live_cards()
	for i in cards.size():
		var card: Control = cards[i]
		var home_y := card.position.y
		card.pivot_offset = card.size * 0.5
		card.position.y = home_y + 70.0
		card.scale = Vector2(0.92, 0.92)
		var t := card.create_tween()
		t.tween_interval(start_delay + i * CARD_STAGGER)
		t.tween_property(card, "position:y", home_y, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(card, "modulate:a", 1.0, 0.2)
		t.parallel().tween_property(card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		card.mouse_entered.connect(_hover.bind(card, true))
		card.mouse_exited.connect(_hover.bind(card, false))
		card.focus_entered.connect(_hover.bind(card, true))
		card.focus_exited.connect(_hover.bind(card, false))


func _hover(card: Control, on: bool) -> void:
	if _done or not is_instance_valid(card):
		return
	if on and _input_ready:
		Sfx.play("ui_hover")
	card.create_tween().tween_property(card, "scale", Vector2.ONE * (1.06 if on else 1.0), 0.12).set_trans(Tween.TRANS_SINE)


func _live_cards() -> Array[Control]:
	var out: Array[Control] = []
	for c in _cards_box.get_children():
		if not c.is_queued_for_deletion():
			out.append(c)
	return out


func _focus_first_card() -> void:
	for child in _cards_box.get_children():
		if not child.is_queued_for_deletion() and child is Button:
			child.grab_focus()
			return


func _make_card(u: UpgradeData, index: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_ALL
	card.pressed.connect(_pick.bind(index))

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.09, 0.08, 0.95)
	style.border_color = u.rarity_color()
	style.set_border_width_all(4)
	style.set_corner_radius_all(10)
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.17, 0.13, 0.98)
	hover.set_border_width_all(7)
	card.add_theme_stylebox_override("normal", style)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("focus", hover)
	card.add_theme_stylebox_override("pressed", hover)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 22
	box.offset_right = -22
	box.offset_top = 26
	box.offset_bottom = -22
	box.add_theme_constant_override("separation", 18)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	box.add_child(_label("%d · %s" % [index + 1, u.rarity_name()], 24, u.rarity_color()))
	box.add_child(_label(u.title, 42, Color.WHITE))
	var desc := _label(u.description, 28, Color(0.85, 0.85, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)
	var owned := RunState.stacks_of(u.id)
	var stacks_text := "Max %d" % u.max_stacks if owned == 0 else "Owned %d / %d" % [owned, u.max_stacks]
	box.add_child(_label(stacks_text, 22, Color(0.6, 0.6, 0.6)))
	return card


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _unhandled_input(event: InputEvent) -> void:
	if _done or not _input_ready or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.physical_keycode
	if key >= KEY_1 and key <= KEY_9 and key - KEY_1 < _choices.size():
		_pick(key - KEY_1)
		get_viewport().set_input_as_handled()
	elif key == KEY_R:
		_reroll()
		get_viewport().set_input_as_handled()


func _reroll() -> void:
	if _done or not _input_ready or _rerolls_left <= 0:
		return
	var current: Array[String] = []
	for u in _choices:
		current.append(u.id)
	var fresh := RunState.roll_choices(RunState.CHOICES_PER_PICK, current, _min_rarity)
	if fresh.is_empty():
		return  # nothing else left to offer; keep the current cards
	_rerolls_left -= 1
	_choices = fresh
	_build_cards()
	_animate_cards_in(0.0)
	_update_reroll_text()
	Sfx.play("card_flip")


func _update_reroll_text() -> void:
	_reroll_button.text = "Reroll (%d)  [R]" % _rerolls_left
	_reroll_button.disabled = _rerolls_left <= 0


func _pick(index: int) -> void:
	if _done or not _input_ready or index < 0 or index >= _choices.size():
		return
	var u := _choices[index]
	RunState.apply(u)
	Sfx.play("upgrade_pick", Vector2.INF, false)
	_play_outro(index, u)


func _play_outro(index: int, u: UpgradeData) -> void:
	# Chosen card pulses, the others drop away, then the screen fades out.
	_done = true
	var cards := _live_cards()
	for i in cards.size():
		var card := cards[i]
		var t := card.create_tween()
		if i == index:
			card.pivot_offset = card.size * 0.5
			t.tween_property(card, "scale", Vector2.ONE * 1.14, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_property(card, "scale", Vector2.ONE * 1.08, 0.12)
		else:
			t.tween_property(card, "modulate:a", 0.0, 0.18)
			t.parallel().tween_property(card, "position:y", card.position.y + 40.0, 0.18)
	var fade := create_tween()
	fade.tween_interval(0.28)
	fade.tween_property(_root, "modulate:a", 0.0, 0.25)
	fade.finished.connect(_finish.bind(u))


func _finish(u: UpgradeData) -> void:
	if is_queued_for_deletion():
		return
	_done = true
	closed.emit(u)
	queue_free()
