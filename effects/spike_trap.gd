extends Node2D

# Spikes under a floor grate. They stay down, poke out as a warning, then shoot
# up. They hurt whoever stands on them, enemies included, so luring enemies
# over a trap is a real tactic. The spikes are drawn in code.

const SHEET: Texture2D = preload("res://assets/tilesets/mainlevbuild.png")
const GRATE: Rect2 = Rect2(496, 288, 32, 32)
const SIZE: float = 64.0  # 4 x 4 floor tiles
const TIME_DOWN: float = 1.7
const TIME_WARN: float = 0.55
const TIME_UP: float = 0.7
const PLAYER_DAMAGE: int = 20
const ENEMY_DAMAGE: int = 45
const HEAR_DISTANCE: float = 300.0  # traps further away stay silent

var time_offset: float = 0.0  # seconds; neighbours use different values

var _time: float = 0.0
var _area: Area2D
var _hit: Array[Node] = []  # one hit per target each time the spikes rise


func _ready() -> void:
	_time = time_offset
	_area = Area2D.new()
	_area.collision_layer = 0
	_area.collision_mask = 16 | 32  # enemy and player hurtboxes
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(SIZE + 16.0, SIZE + 16.0)  # rough check; _stands_here() decides
	shape.shape = rect
	_area.add_child(shape)
	add_child(_area)


func is_up() -> bool:
	return fmod(_time, TIME_DOWN + TIME_WARN + TIME_UP) >= TIME_DOWN + TIME_WARN


func _is_warning() -> bool:
	return not is_up() and fmod(_time, TIME_DOWN + TIME_WARN + TIME_UP) >= TIME_DOWN


func _play_if_near(sound: String) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(global_position) < HEAR_DISTANCE:
		Sfx.play(sound, global_position)


func _physics_process(delta: float) -> void:
	var was_up := is_up()
	var was_warning := _is_warning()
	_time += delta
	if _is_warning() and not was_warning:
		_play_if_near("spike_warn")
	elif is_up() and not was_up:
		_play_if_near("spike_up")
	queue_redraw()
	if not is_up():
		return
	if not was_up:
		_hit.clear()
	for area in _area.get_overlapping_areas():
		var target: Node = area.owner
		if target == null or target in _hit or target.is_in_group("breakable") or not target.has_method("take_damage") or not _stands_here(target):
			continue
		_hit.append(target)
		if target.is_in_group("player"):
			target.take_damage(PLAYER_DAMAGE, global_position)
		else:
			target.take_damage(ENEMY_DAMAGE)


func _stands_here(target: Node2D) -> bool:
	# Hurtboxes cover the whole body. Only the feet (the node's origin) count,
	# so standing just below the grate is safe.
	var feet := to_local(target.global_position)
	return absf(feet.x) <= SIZE * 0.5 and absf(feet.y) <= SIZE * 0.5


func _draw() -> void:
	var half := SIZE * 0.5
	draw_texture_rect_region(SHEET, Rect2(-half, -half, SIZE, SIZE), GRATE, Color(1.9, 1.75, 1.75))
	var t := fmod(_time, TIME_DOWN + TIME_WARN + TIME_UP)
	var height := 0.0
	if t >= TIME_DOWN + TIME_WARN:
		var up := t - TIME_DOWN - TIME_WARN
		height = 26.0 * clampf(up / 0.06, 0.0, 1.0) * clampf((TIME_UP - up) / 0.15, 0.0, 1.0)
	elif t >= TIME_DOWN:
		# Warning: tips out and shaking, with a red glow.
		height = 7.0 + sin(_time * 50.0) * 1.5
		draw_rect(Rect2(-half + 4, -half + 4, SIZE - 8, SIZE - 8), Color(1.6, 0.25, 0.15, 0.28))
	if height <= 0.5:
		return
	for row in 3:
		for col in 3:
			var base := Vector2((col - 1) * 18.0, (row - 1) * 18.0 + 8.0)
			var tip := base + Vector2(0, -height)
			draw_colored_polygon(PackedVector2Array([base + Vector2(-5, 0), tip, base + Vector2(5, 0)]), Color(1.25, 1.25, 1.4))
			draw_colored_polygon(PackedVector2Array([base, tip, base + Vector2(5, 0)]), Color(0.65, 0.65, 0.8))
