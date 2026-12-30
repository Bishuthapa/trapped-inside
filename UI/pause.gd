extends CanvasLayer

signal quit_to_menu
signal restart_requested

func _ready():
	add_to_group("pause_menu")
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIFocus.setup(self)

func toggle_pause():
	var is_paused = get_tree().paused
	
	get_tree().paused = !is_paused
	visible = !is_paused
	if visible:
		UIFocus.focus_first(self)

func _on_resume_pressed() -> void:
	resume()

func resume():
	get_tree().paused = false
	visible = false

func _on_restart_pressed() -> void:
	get_tree().paused = false
	visible = false
	restart_requested.emit()
	get_viewport().set_input_as_handled()

func _on_quit_pressed() -> void:
	get_tree().paused = false
	quit_to_menu.emit()
