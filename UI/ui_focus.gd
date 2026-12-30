class_name UIFocus
extends RefCounted

# Gamepad/keyboard menu support. TextureButtons have no visible focus style,
# so highlight the focused one and give the first visible button focus.
# Every button set up here also gets the menu hover and click sounds.

const FOCUS_TINT: Color = Color(1.35, 1.25, 0.9)
const OWN_SOUND: StringName = &"own_sound"  # meta: this button plays its own click

static var _quiet: bool = false  # focus set by code, not by the player


static func setup(root: Node) -> void:
	for button in _buttons_under(root):
		if not button.focus_entered.is_connected(_on_focus_entered.bind(button)):
			button.focus_entered.connect(_on_focus_entered.bind(button))
			button.focus_exited.connect(_on_focus_exited.bind(button))
			button.mouse_entered.connect(_play_hover.bind(button))
			button.pressed.connect(_play_click.bind(button))


static func focus_first(root: Node) -> void:
	for button in _buttons_under(root):
		if button.is_visible_in_tree() and button.focus_mode != Control.FOCUS_NONE:
			focus_quietly(button)
			return


static func focus_quietly(button: BaseButton) -> void:
	_quiet = true
	button.grab_focus()
	_quiet = false


static func _play_hover(button: BaseButton) -> void:
	if not button.disabled:
		Sfx.play("ui_hover")


static func _play_click(button: BaseButton) -> void:
	if not button.has_meta(OWN_SOUND):
		Sfx.play("ui_click")


static func _buttons_under(root: Node) -> Array[BaseButton]:
	var out: Array[BaseButton] = []
	for node in root.find_children("*", "BaseButton", true, false):
		out.append(node as BaseButton)
	return out


static func _on_focus_entered(button: BaseButton) -> void:
	button.modulate = FOCUS_TINT
	# A mouse click also gives focus; that button already ticked when hovered.
	if not _quiet and not button.is_hovered():
		_play_hover(button)


static func _on_focus_exited(button: BaseButton) -> void:
	button.modulate = Color.WHITE
