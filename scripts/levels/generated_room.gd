extends Node2D

# A procedurally generated combat room. Layout and enemies come from the run
# seed + floor + room number (RunState.room_seed()), so a seed always replays
# the same rooms. Same interface as the hand-made levels: emits
# objective_changed / room_cleared, and asks gamescene to advance the run when
# the player walks through the exit after the room is cleared.

signal objective_changed(text: String)
signal room_cleared()

const WARRIOR: PackedScene = preload("res://scenes/enemies/enemy.tscn")
const GOBLIN: PackedScene = preload("res://scenes/enemies/Goblin.tscn")
const LIZARD: PackedScene = preload("res://scenes/enemies/Lizardman.tscn")
const PILLAR_TURRET: PackedScene = preload("res://scenes/hazards/pillar_turret.tscn")

# Spawn weights per floor: [warrior, goblin, lizardman]
const ENEMY_WEIGHTS: Array = [
	[0.6, 0.4, 0.0],
	[0.4, 0.3, 0.3],
	[0.3, 0.3, 0.4],
]
const MIN_SPAWN_DISTANCE: float = 340.0
const MIN_ENEMY_SPACING: float = 90.0
const TURRET_CHANCE: float = 0.4  # floor 2+, rooms with pillars
const LOCKED_DIM: float = 0.45

@onready var player: CharacterBody2D = $Player
@onready var enemies_node: Node2D = $Enemies

var layout: Dictionary
var _rng := RandomNumberGenerator.new()
var _enemies_left: int = 0
var _exit_open: bool = false
var _door_area: Area2D
var _spawn_points: Array[Vector2] = []


func _ready() -> void:
	_rng.seed = RunState.room_seed()
	layout = RoomBuilder.build(self, _rng, RunState.floor_index)
	_send_tiles_to_back()

	player.global_position = to_global(layout.player_start)
	player.spawn_position = player.global_position

	_build_exit()
	_set_exit_open(false)
	_spawn_turrets()
	_spawn_enemies()
	_emit_objective.call_deferred()


func _send_tiles_to_back() -> void:
	# Tile layers were added after Player/Enemies; draw them underneath.
	var i := 0
	for child in get_children():
		if child is TileMapLayer:
			move_child(child, i)
			i += 1


func _build_exit() -> void:
	_door_area = Area2D.new()
	_door_area.name = "Exit"
	_door_area.collision_layer = 0
	_door_area.collision_mask = 1  # player body
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var door_rect: Rect2 = layout.door_rect
	rect.size = door_rect.size
	shape.shape = rect
	shape.position = door_rect.get_center()
	_door_area.add_child(shape)
	add_child(_door_area)


func _physics_process(_delta: float) -> void:
	# Polled instead of body_entered: a player already standing in the doorway
	# when the room clears still leaves, and since the room is PAUSABLE this
	# waits until the upgrade picker has closed.
	if _exit_open and player in _door_area.get_overlapping_bodies():
		_on_exit_body_entered(player)


func _set_exit_open(open: bool) -> void:
	_exit_open = open
	var door: TileMapLayer = layout.door_layer
	var tint: Color = layout.tint
	if not open:
		door.self_modulate = Color(tint.r * LOCKED_DIM, tint.g * LOCKED_DIM, tint.b * LOCKED_DIM, 1.0)
		return
	# Brighten and pulse so the open exit is easy to spot.
	door.self_modulate = tint
	var pulse := door.create_tween().set_loops()
	pulse.tween_property(door, "self_modulate", tint * 1.35, 0.6).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(door, "self_modulate", tint, 0.6).set_trans(Tween.TRANS_SINE)


func _spawn_enemies() -> void:
	var floor_i: int = RunState.floor_index
	var room_i: int = RunState.room_index
	var count := 3 + floor_i + (room_i - 1)
	var weights: Array = ENEMY_WEIGHTS[clampi(floor_i - 1, 0, ENEMY_WEIGHTS.size() - 1)]
	var hp_mult := 1.0 + 0.15 * (floor_i - 1) + 0.05 * (room_i - 1)
	var dmg_mult := 1.0 + 0.10 * (floor_i - 1)

	for i in count:
		var scene := _pick_enemy(weights)
		var enemy := scene.instantiate() as CharacterBody2D
		# Also collide with pillars and border tiles (physics layer 1) so
		# knockback can't push enemies through them. Keeps the enemy-vs-enemy bit.
		enemy.collision_mask |= 1
		enemies_node.add_child(enemy)
		enemy.global_position = to_global(_random_spawn_point())
		enemy.spawn_point = enemy.global_position
		enemy.aggro_range = 100000.0  # small arena: everyone hunts the player
		if enemy.has_method("scale_stats"):
			enemy.scale_stats(hp_mult, dmg_mult)
		enemy.died.connect(_on_enemy_died)
		_enemies_left += 1


func _pick_enemy(weights: Array) -> PackedScene:
	var scenes: Array[PackedScene] = [WARRIOR, GOBLIN, LIZARD]
	var total := 0.0
	for w in weights:
		total += w
	var roll := _rng.randf() * total
	for i in scenes.size():
		roll -= weights[i]
		if roll <= 0.0:
			return scenes[i]
	return WARRIOR


func _random_spawn_point() -> Vector2:
	var size: Vector2i = layout.size
	var start: Vector2 = layout.player_start
	for attempt in 60:
		var p := Vector2(_rng.randf_range(3, size.x - 3), _rng.randf_range(3, size.y * 0.7)) * RoomBuilder.TILE
		if p.distance_to(start) < MIN_SPAWN_DISTANCE or not RoomBuilder.body_fits(p, size, layout.pillars):
			continue
		var crowded := false
		for q in _spawn_points:
			if p.distance_to(q) < MIN_ENEMY_SPACING:
				crowded = true
				break
		if crowded:
			continue
		_spawn_points.append(p)
		return p
	# Fallback: top-centre, always open floor.
	return Vector2(size.x * 0.5, 4) * RoomBuilder.TILE


func _spawn_turrets() -> void:
	var pillars: Array = layout.pillars
	if RunState.floor_index < 2 or pillars.is_empty() or _rng.randf() > TURRET_CHANCE:
		return
	var hazards := Node2D.new()
	hazards.name = "Hazards"
	add_child(hazards)
	var p: Vector2i = pillars[_rng.randi_range(0, pillars.size() - 1)]
	var turret := PILLAR_TURRET.instantiate() as Node2D
	hazards.add_child(turret)
	turret.global_position = to_global(RoomBuilder.pillar_center(p))


func _emit_objective() -> void:
	objective_changed.emit("%s — Defeat all enemies (%d left)" % [RunState.room_label(), _enemies_left])


func _on_enemy_died(_pos: Vector2) -> void:
	_enemies_left = maxi(_enemies_left - 1, 0)
	if _enemies_left > 0:
		objective_changed.emit("%s — Defeat all enemies (%d left)" % [RunState.room_label(), _enemies_left])
		return
	_set_exit_open(true)
	objective_changed.emit("%s — Room cleared! Take the exit" % RunState.room_label())
	room_cleared.emit.call_deferred()


func _on_exit_body_entered(body: Node2D) -> void:
	if not _exit_open or not body.is_in_group("player"):
		return
	_exit_open = false  # one trigger only
	var game_scene := get_parent()
	if game_scene and game_scene.has_method("advance_run"):
		game_scene.call_deferred("advance_run")
