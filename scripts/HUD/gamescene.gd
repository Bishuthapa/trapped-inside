extends Node2D

const GAME_OVER_SCENE: PackedScene = preload("res://UI/game_over.tscn")
const GAME_COMPLETE_SCENE: PackedScene = preload("res://UI/game_complete.tscn")
const LOADING_SCENE: PackedScene = preload("res://UI/LoadingScene.tscn")
const UPGRADE_PICKER_SCRIPT: Script = preload("res://UI/upgrade_picker.gd")
const TRANSITION_DURATION: float = 3.0       # new floor
const ROOM_TRANSITION_DURATION: float = 0.9  # next room on the same floor

const FINALE_MESSAGES: Dictionary = {
	"level_1_map.tscn": "The Cells — The guard room. Find the key.",
	"level_2_map.tscn": "The Deep Halls — Deeper inside. The air gets colder.",
	"level_3_map.tscn": "The Final Chamber — One last room. Find a way out.",
}
const FLOOR_TINT: Color = Color(1.08, 1.05, 0.98, 1.0)

@onready var HUD: Control = $UI/HUD
@onready var _pause_menu: CanvasLayer = $UI/pause
@onready var _player_data: PlayerDataService = get_node("/root/PlayerData")
var current_level: Node2D
var _is_loading: bool = false
var _game_over_ui: CanvasLayer
var _game_complete_ui: CanvasLayer
var _loading_ui: CanvasLayer
var _upgrade_picker: CanvasLayer
var _advance_pending: bool = false
var _completing: bool = false  # ending story is playing
var _clear_beat: bool = false  # between the last kill and the upgrade picker
var _clear_banner: Label

const CLEAR_BEAT_TIME: float = 0.9  # let the kill land and bones fly in first
const FONT: FontFile = preload("res://UI/PirataOne-Regular.ttf")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_vignette()
	_player_data.game_over.connect(_on_game_over)
	current_level = _find_level_node()
	_start_game_music()
	_make_pausable(current_level)
	_apply_floor_tint(current_level)
	_record_level_reached()
	_connect_player_to_hud()
	_connect_level_events()
	_wire_pause_menu()


func _record_level_reached() -> void:
	SaveData.record_level_reached(RunState.floor_index)


func _wire_pause_menu() -> void:
	if _pause_menu == null:
		return
	if _pause_menu.has_signal("quit_to_menu") and not _pause_menu.quit_to_menu.is_connected(_on_pause_quit_to_menu):
		_pause_menu.quit_to_menu.connect(_on_pause_quit_to_menu)
	if _pause_menu.has_signal("restart_requested") and not _pause_menu.restart_requested.is_connected(_on_pause_restart_requested):
		_pause_menu.restart_requested.connect(_on_pause_restart_requested)


func _on_pause_restart_requested() -> void:
	RunState.bank_bones(false)  # keep what was collected
	# Prefer letting scenehandler own the transition (proper main-menu flow),
	# but fall back to a plain scene reload when this level is run standalone
	# (e.g. F6 "play current scene" in the editor) and no scenehandler exists.
	var scene_handler: Node = get_tree().root.get_node_or_null("scenehandler")
	if scene_handler and scene_handler.has_method("restart_game"):
		scene_handler.restart_game()
	else:
		get_tree().paused = false
		get_tree().reload_current_scene()


func _on_pause_quit_to_menu() -> void:
	RunState.bank_bones(false)
	var scene_handler: Node = get_tree().root.get_node_or_null("scenehandler")
	if scene_handler and scene_handler.has_method("go_to_main_menu"):
		scene_handler.go_to_main_menu()
	else:
		get_tree().paused = false
		get_tree().quit()


func _start_game_music() -> void:
	_update_music()


func _update_music() -> void:
	# Epic track for champion and survival rooms and the finales with bosses (floors 2-3),
	# the quiet one elsewhere. The room's _ready runs before this, so ask it directly.
	var champion_room: bool = current_level != null and current_level.has_method("is_boss_room") and current_level.is_boss_room()
	if champion_room or RunState.room_kind == "survival" or (RunState.is_finale() and RunState.floor_index >= 2):
		Music.play("boss")
	else:
		Music.play("explore")


func _unhandled_input(event: InputEvent) -> void:
	if _is_loading or _completing:
		return
	if _game_over_ui and is_instance_valid(_game_over_ui):
		return
	if _game_complete_ui and is_instance_valid(_game_complete_ui):
		return
	if _upgrade_picker and is_instance_valid(_upgrade_picker):
		return
	if not (event.is_action_pressed("escape") or event.is_action_pressed("ui_cancel")):
		return
	if _pause_menu.has_method("toggle_pause"):
		_pause_menu.toggle_pause()
		get_viewport().set_input_as_handled()


func load_level(level_scene_path: String) -> void:
	_player_data.apply_room_transition()
	_transition_to_level(level_scene_path)


func advance_run() -> void:
	# Called by a room's exit / a finale's door: move to the next room in the run.
	if _is_loading:
		return
	if _clear_beat or (_upgrade_picker and is_instance_valid(_upgrade_picker)):
		# The pick comes first: never skip it or unpause under it.
		_advance_pending = true
		return
	var path := RunState.advance_room()
	if path == "":
		_on_level_completed()
		return
	var new_floor := RunState.is_new_floor()
	_player_data.apply_room_transition(new_floor)
	_transition_to_level(path, TRANSITION_DURATION if new_floor else ROOM_TRANSITION_DURATION)


func _transition_to_level(level_scene_path: String, duration: float = TRANSITION_DURATION) -> void:
	if _is_loading:
		return
	_is_loading = true

	get_tree().paused = false
	_pause_menu.visible = false

	_loading_ui = LOADING_SCENE.instantiate() as CanvasLayer
	if _loading_ui.has_method("set_message"):
		_loading_ui.set_message(_get_loading_message(level_scene_path) + "\n" + Tips.random())
	if _loading_ui.has_method("set_duration"):
		_loading_ui.set_duration(duration)
	$UI.add_child(_loading_ui)

	ResourceLoader.load_threaded_request(level_scene_path)

	await get_tree().create_timer(duration).timeout

	if _loading_ui and is_instance_valid(_loading_ui):
		_loading_ui.queue_free()
		_loading_ui = null

	await _swap_level(level_scene_path)
	_is_loading = false


func _swap_level(level_scene_path: String) -> void:
	if current_level and is_instance_valid(current_level):
		var old_level := current_level
		current_level = null
		old_level.queue_free()
		await old_level.tree_exited

	var level_scene := await _fetch_level_scene(level_scene_path)
	if level_scene == null:
		push_error("Failed to load level scene: %s" % level_scene_path)
		return

	current_level = level_scene.instantiate()
	_make_pausable(current_level)
	add_child(current_level)
	move_child(current_level, 0)
	_apply_floor_tint(current_level)

	await get_tree().process_frame
	_record_level_reached()
	_update_music()
	_connect_player_to_hud()
	_connect_level_events()


func _get_loading_message(level_scene_path: String) -> String:
	for key in FINALE_MESSAGES:
		if level_scene_path.ends_with(key):
			return "Floor %d: %s" % [RunState.floor_index, FINALE_MESSAGES[key]]
	return RunState.room_label()


func _fetch_level_scene(level_scene_path: String) -> PackedScene:
	var status := ResourceLoader.load_threaded_get_status(level_scene_path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(level_scene_path)

	if status == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(level_scene_path) as PackedScene

	push_error("Threaded load failed for: %s" % level_scene_path)
	return load(level_scene_path) as PackedScene


func _make_pausable(level: Node) -> void:
	# GameScene runs with PROCESS_MODE_ALWAYS so its menus work while paused.
	# The level (player, enemies, hazards) would inherit that and keep running,
	# so mark it PAUSABLE: get_tree().paused then really freezes gameplay.
	if level:
		level.process_mode = Node.PROCESS_MODE_PAUSABLE


func _find_level_node() -> Node2D:
	for child in get_children():
		if child == HUD.get_parent():
			continue
		if child is Node2D:
			return child
	return null


func _apply_floor_tint(level: Node) -> void:
	# Darken the world and light every candle. Runs for generated rooms and
	# the hand-made levels alike (both have a "candles" TileMapLayer).
	if level == null:
		return
	var dark := CanvasModulate.new()
	dark.name = "Darkness"
	dark.color = Visuals.AMBIENT
	level.add_child(dark)
	var candles := level.find_child("candles", false, false) as TileMapLayer
	if candles == null:
		return
	var placed: Array[Vector2] = []
	for cell in candles.get_used_cells():
		var pos := candles.map_to_local(cell)
		var near := false
		for q in placed:
			if q.distance_to(pos) < 72.0:
				near = true
				break
		if near:
			continue
		placed.append(pos)
		Visuals.add_light(candles, pos, Visuals.CANDLE_COLOR, 190.0, 0.85, true)


func _build_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	layer.name = "Vignette"
	var rect := TextureRect.new()
	var g := Gradient.new()
	# Set offsets/colors together: add_point() re-sorts, so set_color(i) is fragile.
	g.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.42)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.5)
	rect.texture = tex
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	add_child(layer)


func _connect_player_to_hud() -> void:
	var player: CharacterBody2D = get_tree().get_first_node_in_group("player")
	if player == null or not is_instance_valid(player):
		return
	if player.has_method("sync_from_player_data"):
		player.sync_from_player_data()
	if not player.update_hp_bar.is_connected(HUD.update_hp_bar):
		player.update_hp_bar.connect(HUD.update_hp_bar)
	if player.has_signal("attack_cooldown_changed") and not player.attack_cooldown_changed.is_connected(HUD.update_attack_cooldown):
		player.attack_cooldown_changed.connect(HUD.update_attack_cooldown)
	if player.has_signal("dash_cooldown_changed") and not player.dash_cooldown_changed.is_connected(HUD.update_dash_cooldown):
		player.dash_cooldown_changed.connect(HUD.update_dash_cooldown)


func _connect_level_events() -> void:
	if current_level == null or not is_instance_valid(current_level):
		return
	if current_level.has_signal("objective_changed"):
		var objective_cb := Callable(HUD, "update_objective")
		if not current_level.is_connected("objective_changed", objective_cb):
			current_level.connect("objective_changed", HUD.update_objective)
	if current_level.has_signal("room_cleared"):
		var cleared_cb := Callable(self, "_on_room_cleared")
		if not current_level.is_connected("room_cleared", cleared_cb):
			current_level.connect("room_cleared", cleared_cb)
	if current_level.has_signal("completed"):
		var completed_cb := Callable(self, "_on_level_completed")
		if not current_level.is_connected("completed", completed_cb):
			current_level.connect("completed", completed_cb)


func _on_room_cleared() -> void:
	if _clear_beat or (_upgrade_picker and is_instance_valid(_upgrade_picker)):
		return
	if (_game_over_ui and is_instance_valid(_game_over_ui)) or (_game_complete_ui and is_instance_valid(_game_complete_ui)):
		return
	# A short beat first: banner, bones fly in, then the picker fades up.
	_clear_beat = true
	_show_clear_banner(current_level.clear_banner() if current_level.has_method("clear_banner") else "Room cleared!")
	get_tree().call_group("bones", "attract")
	# process_always = false: if the player pauses during the beat, it waits.
	await get_tree().create_timer(CLEAR_BEAT_TIME, false).timeout
	_clear_beat = false
	if not is_inside_tree() or _is_loading:
		return
	if (_game_over_ui and is_instance_valid(_game_over_ui)) or (_game_complete_ui and is_instance_valid(_game_complete_ui)):
		return
	_open_upgrade_picker()


func _show_clear_banner(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	label.offset_left = -500
	label.offset_right = 500
	label.offset_top = 200
	label.offset_bottom = 300
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 84)
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$UI.add_child(label)
	_clear_banner = label
	label.pivot_offset = Vector2(500, 50)
	label.scale = Vector2(0.6, 0.6)
	label.modulate.a = 0.0
	var t := label.create_tween()
	t.tween_property(label, "scale", Vector2(1.08, 1.08), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(label, "modulate:a", 1.0, 0.15)
	t.tween_property(label, "scale", Vector2.ONE, 0.12)
	# Total ~0.85 s: gone just before the picker fades up (CLEAR_BEAT_TIME).
	t.tween_interval(0.3)
	t.tween_property(label, "modulate:a", 0.0, 0.25)
	t.parallel().tween_property(label, "position:y", label.position.y - 30.0, 0.25)
	t.finished.connect(label.queue_free)


func _open_upgrade_picker() -> void:
	if is_instance_valid(_clear_banner):
		_clear_banner.queue_free()  # never overlap the picker title
	_pause_menu.visible = false
	get_tree().paused = true
	_upgrade_picker = CanvasLayer.new()
	_upgrade_picker.set_script(UPGRADE_PICKER_SCRIPT)
	_upgrade_picker.closed.connect(_on_upgrade_picked)
	$UI.add_child(_upgrade_picker)


func _on_upgrade_picked(_upgrade: UpgradeData) -> void:
	_upgrade_picker = null
	get_tree().paused = false
	if _advance_pending:
		_advance_pending = false
		advance_run()


func _on_game_over() -> void:
	if _game_over_ui and is_instance_valid(_game_over_ui):
		return

	_player_data.mark_run_ended()
	SaveData.record_run_ended(false, _player_data.enemies_killed, _player_data.get_run_time_seconds())
	RunState.bank_bones(false)
	Music.stop(0.6)
	Sfx.play("defeat", Vector2.INF, false)
	get_tree().paused = true
	_game_over_ui = GAME_OVER_SCENE.instantiate()
	$UI.add_child(_game_over_ui)
	_game_over_ui.return_to_menu_pressed.connect(_on_game_over_return_to_menu)


func _on_game_over_return_to_menu() -> void:
	get_tree().paused = false
	if _game_over_ui and is_instance_valid(_game_over_ui):
		_game_over_ui.queue_free()
		_game_over_ui = null

	var scene_handler: Node = get_tree().root.get_node_or_null("scenehandler")
	if scene_handler and scene_handler.has_method("go_to_main_menu"):
		scene_handler.go_to_main_menu()


func _on_level_completed() -> void:
	if _completing or (_game_complete_ui and is_instance_valid(_game_complete_ui)):
		return
	_completing = true
	_player_data.mark_run_ended()
	SaveData.record_run_ended(true, _player_data.enemies_killed, _player_data.get_run_time_seconds())
	RunState.bank_bones(true)
	Music.stop(0.6)
	Sfx.play("victory", Vector2.INF, false)
	get_tree().paused = true
	# Short ending first; the results screen appears when it finishes.
	var story := CanvasLayer.new()
	story.set_script(preload("res://UI/story.gd"))
	story.slides = story.ending_slides()
	$UI.add_child(story)
	await story.finished
	_game_complete_ui = GAME_COMPLETE_SCENE.instantiate()
	$UI.add_child(_game_complete_ui)
	_game_complete_ui.return_to_menu_pressed.connect(_on_game_complete_return_to_menu)
	_game_complete_ui.restart_pressed.connect(_on_game_complete_restart)


func _on_game_complete_return_to_menu() -> void:
	get_tree().paused = false
	if _game_complete_ui and is_instance_valid(_game_complete_ui):
		_game_complete_ui.queue_free()
		_game_complete_ui = null
	var scene_handler: Node = get_tree().root.get_node_or_null("scenehandler")
	if scene_handler and scene_handler.has_method("go_to_main_menu"):
		scene_handler.go_to_main_menu()


func _on_game_complete_restart() -> void:
	get_tree().paused = false
	if _game_complete_ui and is_instance_valid(_game_complete_ui):
		_game_complete_ui.queue_free()
		_game_complete_ui = null
	var scene_handler: Node = get_tree().root.get_node_or_null("scenehandler")
	if scene_handler and scene_handler.has_method("restart_game"):
		scene_handler.restart_game()
