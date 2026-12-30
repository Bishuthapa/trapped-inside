extends Control

const LOW_HP_RATIO: float = 0.3

@onready var _hearts: Array[TextureRect] = [%Heart1, %Heart2, %Heart3]
@onready var _player_data: PlayerDataService = get_node("/root/PlayerData")

var _vignette: ColorRect
var _bones_label: Label
var _upgrades_label: Label
var _vignette_tween: Tween


func _ready() -> void:
	_build_low_hp_vignette()
	_build_run_info()
	_make_compact()
	_player_data.lives_changed.connect(update_lives)
	_player_data.hp_changed.connect(_on_player_data_hp_changed)
	_player_data.kills_changed.connect(update_kills)
	update_lives(_player_data.lives)
	_on_player_data_hp_changed(_player_data.hitpoints, _player_data.max_hp)
	update_kills(_player_data.enemies_killed)
	update_objective("Explore the area")
	%AttackCooldownBar.value = 100.0
	%DashCooldownBar.value = 100.0


func update_kills(total: int) -> void:
	if has_node("%KillCounter"):
		%KillCounter.text = "Enemies slain: %d" % total


func _make_compact() -> void:
	# The view is now filled by the room, so the HUD has to stay out of it.
	const SCALE := 0.62
	for path in ["Hitpoints", "TextureRect", "Lives", "CooldownPanel"]:
		var c := get_node(path) as Control
		c.scale = Vector2.ONE * SCALE
		c.position = c.position * SCALE - Vector2(20, 14)
	# The sword only pauses briefly after a combo; a bar for it is noise.
	$CooldownPanel/AttackLabel.visible = false
	$CooldownPanel/AttackCooldownBar.visible = false
	%KillCounter.visible = false
	var objective := $ObjectivePanel as Control
	objective.pivot_offset = Vector2(objective.size.x * 0.5, 0)
	objective.scale = Vector2.ONE * 0.75
	for l in [_bones_label, _upgrades_label]:
		l.size.x = 360
		l.position.x = 1400
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bones_label.position.y = 20
	_upgrades_label.position.y = 60


func _build_run_info() -> void:
	# Under the kill counter: bones this run and the upgrades picked so far.
	var font: Font = %KillCounter.get_theme_font("font")
	_bones_label = Label.new()
	_bones_label.position = %KillCounter.position + Vector2(0, 44)
	_bones_label.add_theme_font_override("font", font)
	_bones_label.add_theme_font_size_override("font_size", 30)
	_bones_label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.84))
	_bones_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_bones_label.add_theme_constant_override("outline_size", 6)
	add_child(_bones_label)
	_upgrades_label = Label.new()
	_upgrades_label.position = %KillCounter.position + Vector2(0, 84)
	_upgrades_label.add_theme_font_override("font", font)
	_upgrades_label.add_theme_font_size_override("font_size", 22)
	_upgrades_label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	_upgrades_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_upgrades_label.add_theme_constant_override("outline_size", 5)
	add_child(_upgrades_label)
	RunState.bones_changed.connect(_on_bones_changed)
	RunState.upgrades_changed.connect(_on_upgrades_changed)
	_on_bones_changed(RunState.bones_this_run)
	_on_upgrades_changed()


func _on_bones_changed(total: int) -> void:
	_bones_label.text = "Bones: %d" % total


func _on_upgrades_changed() -> void:
	_upgrades_label.text = "\n".join(RunState.picked_titles())


func _build_low_hp_vignette() -> void:
	_vignette = ColorRect.new()
	_vignette.color = Color(0.7, 0.0, 0.0, 0.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_vignette)
	move_child(_vignette, 0)


func _set_low_hp_vignette(active: bool) -> void:
	if active:
		if _vignette_tween and _vignette_tween.is_valid():
			return
		_vignette_tween = create_tween().set_loops()
		_vignette_tween.tween_property(_vignette, "color:a", 0.22, 0.55).set_trans(Tween.TRANS_SINE)
		_vignette_tween.tween_property(_vignette, "color:a", 0.05, 0.55).set_trans(Tween.TRANS_SINE)
	else:
		if _vignette_tween and _vignette_tween.is_valid():
			_vignette_tween.kill()
			_vignette_tween = null
		_vignette.color.a = 0.0


func update_hp_bar(new_value: int) -> void:
	%HitpointsBar.value = new_value


func update_lives(lives: int) -> void:
	for i in _hearts.size():
		_hearts[i].visible = i < lives


func update_objective(text: String) -> void:
	%ObjectiveLabel.text = text


func update_attack_cooldown(ready_ratio: float) -> void:
	%AttackCooldownBar.value = clampf(ready_ratio, 0.0, 1.0) * 100.0


func update_dash_cooldown(ready_ratio: float) -> void:
	%DashCooldownBar.value = clampf(ready_ratio, 0.0, 1.0) * 100.0


func _on_player_data_hp_changed(hitpoints: int, hitpoint_max: int) -> void:
	if hitpoint_max <= 0:
		return
	@warning_ignore("integer_division")
	update_hp_bar(hitpoints * 100 / hitpoint_max)
	_set_low_hp_vignette(hitpoints > 0 and float(hitpoints) / hitpoint_max <= LOW_HP_RATIO)
