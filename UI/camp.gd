extends Control

# The Camp: spend banked bones on permanent unlocks (UnlockCatalog).
# Opened from the main menu; built in code so the catalog drives the layout.

signal closed()

const FONT: FontFile = preload("res://UI/PirataOne-Regular.ttf")
const CATEGORY_COLORS: Dictionary = {
	"power": Color(0.95, 0.75, 0.35),
	"variety": Color(0.45, 0.8, 1.0),
	"skin": Color(0.8, 0.55, 1.0),
}

var _bones_label: Label
var _grid: GridContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.025, 0.04, 0.94)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)

	column.add_child(_label("The Camp", 72, Color(1.0, 0.85, 0.55)))
	column.add_child(_label("Spend the bones you carried out of the dungeon.", 28, Color(0.8, 0.8, 0.75)))
	_bones_label = _label("", 40, Color(0.96, 0.93, 0.84))
	column.add_child(_bones_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 20)
	_grid.add_theme_constant_override("v_separation", 20)
	scroll.add_child(_grid)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(240, 60)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.add_theme_font_override("font", FONT)
	back.add_theme_font_size_override("font_size", 34)
	back.pressed.connect(_close)
	column.add_child(back)

	_refresh()


func _refresh() -> void:
	_bones_label.text = "Bones: %d" % SaveData.get_bones()
	for c in _grid.get_children():
		c.queue_free()
	for u in UnlockCatalog.all():
		_grid.add_child(_card(u))
	UIFocus.setup(self)
	_focus_first.call_deferred()


func _focus_first() -> void:
	for b in find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion():
			UIFocus.focus_quietly(b)
			return


func _card(u: Dictionary) -> Control:
	var owned := SaveData.is_unlocked(u.id)
	var locked: bool = u.requires != "" and not SaveData.is_unlocked(u.requires)
	var color: Color = CATEGORY_COLORS.get(u.category, Color.WHITE)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 210)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.09, 0.08, 0.95) if not owned else Color(0.08, 0.13, 0.08, 0.95)
	style.border_color = color if not locked else Color(0.35, 0.35, 0.35)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_label(u.title, 38, color if not locked else Color(0.6, 0.6, 0.6)))
	var desc := _label(u.description, 24, Color(0.85, 0.85, 0.8))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(desc)

	var button := Button.new()
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 28)
	button.custom_minimum_size = Vector2(0, 48)
	if owned and u.category == "skin":
		var equipped: bool = SaveData.get_setting("skin") == u.id
		button.text = "Equipped (click to remove)" if equipped else "Equip"
		button.set_meta(UIFocus.OWN_SOUND, true)
		button.pressed.connect(_toggle_skin.bind(u.id))
	elif owned:
		button.text = "Owned"
		button.disabled = true
	elif locked:
		button.text = "Requires %s" % UnlockCatalog.by_id(u.requires).get("title", "?")
		button.disabled = true
	else:
		button.text = "Buy — %d bones" % int(u.cost)
		button.disabled = SaveData.get_bones() < int(u.cost)
		button.set_meta(UIFocus.OWN_SOUND, true)
		button.pressed.connect(_buy.bind(u.id))
	box.add_child(button)
	return panel


func _toggle_skin(id: String) -> void:
	SaveData.set_setting("skin", "" if SaveData.get_setting("skin") == id else id)
	Sfx.play("equip")
	_refresh()


func _buy(id: String) -> void:
	if UnlockCatalog.buy(id):
		Sfx.play("buy", Vector2.INF, false)
		_refresh()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("escape"):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	closed.emit()
	queue_free()
