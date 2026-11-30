extends Node

@export var main_menu_packed: PackedScene
@export var game_scene_packed: PackedScene

var main_menu: Control
var current_game: Node = null

@onready var _player_data: PlayerDataService = get_node("/root/PlayerData")


func _ready() -> void:
	load_main_menu("start")


func load_main_menu(_origin: String) -> void:
	clear_scene()
	Music.stop(0.5)  # the menu scene plays its own track

	main_menu = main_menu_packed.instantiate()
	add_child(main_menu)

	main_menu.new_game_pressed.connect(new_game)
	main_menu.settings_pressed.connect(settings)
	main_menu.exit_pressed.connect(exit_game)

func new_game(_origin: String) -> void:
	if not bool(SaveData.get_setting("intro_seen")):
		_play_intro()
		return
	call_deferred("_begin_game")


func _play_intro() -> void:
	var story := CanvasLayer.new()
	story.set_script(preload("res://UI/story.gd"))
	story.slides = story.intro_slides()
	story.finished.connect(func() -> void:
		SaveData.set_setting("intro_seen", true)
		call_deferred("_begin_game"))
	add_child(story)


func restart_game() -> void:
	get_tree().paused = false
	call_deferred("_begin_game")


func _begin_game() -> void:
	get_tree().paused = false
	current_game = null
	clear_scene()
	await get_tree().process_frame

	_player_data.reset_for_new_game()
	SaveData.record_run_started()
	RunState.start_run()
	current_game = game_scene_packed.instantiate()
	add_child(current_game)


func go_to_main_menu():
	get_tree().paused = false
	clear_scene()
	load_main_menu("pause")


func clear_scene() -> void:
	for child in get_children():
		if child != self:
			remove_child(child)
			child.queue_free()



func settings(_origin: String) -> void:
	pass


func exit_game(_origin: String) -> void:
	get_tree().quit()
