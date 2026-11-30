extends Control

@onready var v_box_container: VBoxContainer = $TextureRect/CenterContainer/VBoxContainer
@onready var setting: Panel = $Setting
@onready var how_to_play: Panel = $HowToPlay

signal new_game_pressed(origin: String)
signal settings_pressed(origin: String)
signal exit_pressed(origin: String)

func _ready():
	v_box_container.visible = true
	setting.visible = false
	how_to_play.visible = false
	_add_accessibility_toggles()
	_add_camp_button()
	UIFocus.setup(self)
	UIFocus.focus_first.call_deferred(v_box_container)


func _add_camp_button() -> void:
	# Clone the How To Play button so the Camp matches the menu style.
	var template: TextureButton = v_box_container.get_node("howtoplay")
	var camp := template.duplicate(Node.DUPLICATE_USE_INSTANTIATION) as TextureButton
	camp.name = "camp"
	for c in camp.get_signal_connection_list("pressed"):
		camp.pressed.disconnect(c.callable)
	camp.get_node("Label").text = "CAMP"
	v_box_container.add_child(camp)
	v_box_container.move_child(camp, v_box_container.get_node("new game").get_index() + 1)
	camp.pressed.connect(_open_camp)
	# Five buttons: shrink them a little so the column still fits the screen.
	for b in v_box_container.get_children():
		if b is TextureButton:
			b.custom_minimum_size.y = 120


func _open_camp() -> void:
	var camp := Control.new()
	camp.set_script(preload("res://UI/camp.gd"))
	v_box_container.visible = false
	camp.closed.connect(func() -> void: _show_main_panel())
	add_child(camp)


func _add_accessibility_toggles() -> void:
	# Built in code so the .tscn stays untouched; styled like the Fullscreen toggle.
	var options_box: VBoxContainer = $Setting/VBoxContainer
	var template: CheckButton = options_box.get_node_or_null("CheckButton as screencontrol")
	for entry in [["screen_shake", "Screen shake"], ["hitstop", "Hit slow-motion"]]:
		var toggle := CheckButton.new()
		toggle.text = entry[1]
		toggle.button_pressed = bool(SaveData.get_setting(entry[0]))
		if template:
			toggle.add_theme_font_override("font", template.get_theme_font("font"))
			toggle.add_theme_font_size_override("font_size", template.get_theme_font_size("font_size"))
		toggle.toggled.connect(func(on: bool) -> void: SaveData.set_setting(entry[0], on))
		options_box.add_child(toggle)

func _on_new_game_pressed() -> void:
	$"TextureRect/CenterContainer/VBoxContainer/new game/click".play()
	new_game_pressed.emit("main_menu")

func _on_settings_pressed() -> void:
	$TextureRect/CenterContainer/VBoxContainer/settings/click.play()
	settings_pressed.emit("main_menu")
	v_box_container.visible = false
	setting.visible = true
	UIFocus.focus_first(setting)

func _on_exit_pressed() -> void:
	$TextureRect/CenterContainer/VBoxContainer/exit/click.play()
	exit_pressed.emit("main_menu")

func _on_new_game_mouse_entered() -> void:
	$"TextureRect/CenterContainer/VBoxContainer/new game/hover".play()

func _on_settings_mouse_entered() -> void:
	$TextureRect/CenterContainer/VBoxContainer/settings/hover2.play()

func _on_exit_mouse_entered() -> void:
	$TextureRect/CenterContainer/VBoxContainer/exit/hover3.play()

func _on_ready() -> void:
	$AudioStreamPlayer2D.play()

func _on_animation_player_ready() -> void:
	$AnimationPlayer.play("fadein")

func _on_backoption_2_pressed() -> void:
	_show_main_panel()

func _show_main_panel() -> void:
	v_box_container.visible = true
	setting.visible = false
	how_to_play.visible = false
	UIFocus.focus_first(v_box_container)


func _on_how_to_play_pressed() -> void:
	v_box_container.visible = false
	how_to_play.visible = true
	UIFocus.focus_first(how_to_play)


func _on_how_to_play_back_pressed() -> void:
	_show_main_panel()
