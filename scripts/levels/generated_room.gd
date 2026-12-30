extends Node2D

# A procedurally generated combat room. Layout and enemies come from the run
# seed + floor + room number (RunState.room_seed()), so a seed always replays
# the same rooms. Same interface as the hand-made levels: emits
# objective_changed / room_cleared, and asks gamescene to advance the run when
# the player walks through an exit after the room is cleared.
#
# RunState.room_kind decides what the room is:
#   fight     kill everything (in waves)
#   elite     fewer enemies, some of them golden elites; rare upgrade
#   survival  hold out until the timer ends; enemies keep coming
#   treasure  a chest inside a ring of spikes; exits open from the start
#   rest      a healing well; exits open from the start
#   champion  the floor's mini-boss

signal objective_changed(text: String)
signal room_cleared()

const WARRIOR: PackedScene = preload("res://scenes/enemies/enemy.tscn")
const GOBLIN: PackedScene = preload("res://scenes/enemies/Goblin.tscn")
const LIZARD: PackedScene = preload("res://scenes/enemies/Lizardman.tscn")
const SHIELD_KNIGHT: PackedScene = preload("res://scenes/enemies/ShieldKnight.tscn")
const SHAMAN: PackedScene = preload("res://scenes/enemies/GoblinShaman.tscn")
const SUMMON_CIRCLE: Script = preload("res://effects/summon_circle.gd")
const SHAMAN_SCRIPT: Script = preload("res://scripts/enemies/goblin_shaman.gd")
const SUMMON_TIME: float = 0.7     # circle shows this long before the enemy appears
const SUMMON_STAGGER: float = 0.12
const SPIKE_TRAP: Script = preload("res://effects/spike_trap.gd")
const CHEST: Script = preload("res://effects/treasure_chest.gd")
const HEALING_WELL: Script = preload("res://effects/healing_well.gd")
const BONE: Script = preload("res://effects/bone_pickup.gd")
const PILLAR_TURRET: PackedScene = preload("res://scenes/hazards/pillar_turret.tscn")

# Spawn weights per floor: [warrior, goblin, lizardman, shield knight, shaman]
const ENEMY_WEIGHTS: Array = [
	[0.5, 0.35, 0.0, 0.15, 0.0],
	[0.3, 0.25, 0.2, 0.15, 0.1],
	[0.2, 0.2, 0.25, 0.2, 0.15],
]
const FIRST_ROOM_WEIGHTS: Array = [1.0, 0.0, 0.0, 0.0, 0.0]
const FIRST_WAVE: int = 3
const WAVE_SIZE: int = 3
const MIN_SPAWN_DISTANCE: float = 300.0
const MIN_ENEMY_SPACING: float = 90.0
const TURRET_CHANCE: float = 0.4  # floor 2+, rooms with pillars
const TRAP_CHANCE: float = 0.6    # fight rooms after the first one
const TRAP_TILES: int = 4         # traps are 4 x 4 tiles
const SURVIVAL_TIME: float = 20.0 # + 5 s per floor
const SURVIVAL_SPAWN_GAP: float = 1.2
const LOCKED_DIM: float = 0.45

# Mini-boss: the last generated room of each floor. One champion per floor,
# a champion version of an enemy the player already knows.
const BOSS_FONT: FontFile = preload("res://UI/PirataOne-Regular.ttf")
const MINI_BOSSES: Array = [
	{"title": "Goblin Chief", "scene": "goblin", "hp": 750, "dmg": 1.4},
	{"title": "Lizard Brute", "scene": "lizard", "hp": 1100, "dmg": 1.5},
	{"title": "Warrior Champion", "scene": "warrior", "hp": 1500, "dmg": 1.6},
]

@onready var player: CharacterBody2D = $Player
@onready var enemies_node: Node2D = $Enemies

var layout: Dictionary
var _rng := RandomNumberGenerator.new()
var _enemies_left: int = 0  # alive + still to come
var _waiting: int = 0       # enemies that arrive in a later wave
var _exit_open: bool = false
var _doors: Array[Dictionary] = []  # {area, kind, sign}
var _survive_left: float = 0.0      # > 0 while a survival room is running
var _spawn_gap: float = 0.0
var _elites_to_spawn: int = 0
var _last_second: int = -1
var _spawn_points: Array[Vector2] = []
var _boss: CharacterBody2D
var _boss_bar: ProgressBar
var _boss_ui: CanvasLayer


func _ready() -> void:
	_rng.seed = RunState.room_seed()
	var kinds := RunState.door_options()
	var special := RunState.room_kind in ["treasure", "rest"]
	var clutter := 11 if RunState.room_kind == "treasure" else 6
	layout = RoomBuilder.build(self, _rng, RunState.floor_index, kinds.size(), special, clutter)
	_spawn_traps()
	_send_tiles_to_back()

	player.global_position = to_global(layout.player_start)
	player.spawn_position = player.global_position
	player.limit_camera(Rect2(to_global(layout.camera_area.position), layout.camera_area.size))
	player.snap_camera()

	_build_exits(kinds)
	if special:
		# Nothing to fight: go in, take what you want, leave when you like.
		if RunState.room_kind == "treasure":
			_place_chest()
		else:
			_place_well()
		_set_exit_open(true)
		_emit_objective.call_deferred()
		return
	_set_exit_open(false)
	_spawn_turrets()
	if RunState.room_kind == "survival":
		_survive_left = SURVIVAL_TIME + 5.0 * RunState.floor_index
	_spawn_enemies()
	Sfx.play.call_deferred("summon", Vector2.INF, false)
	if is_boss_room():
		_spawn_boss()
	_emit_objective.call_deferred()


func is_boss_room() -> bool:
	return RunState.room_index == RunState.ROOMS_PER_FLOOR


func clear_banner() -> String:
	match RunState.room_kind:
		"champion": return "Champion defeated!"
		"elite": return "Elites defeated!"
		"survival": return "You survived!"
	return "Room cleared!"


func _send_tiles_to_back() -> void:
	# Tile layers were added after Player/Enemies; draw them underneath.
	var i := 0
	for child in get_children():
		if child is TileMapLayer or child.name in ["Props", "Traps"]:
			move_child(child, i)
			i += 1


func _build_exits(kinds: Array[String]) -> void:
	for i in kinds.size():
		var door_rect: Rect2 = layout.door_rects[i]
		var area := Area2D.new()
		area.collision_layer = 0
		area.collision_mask = 1  # player body
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = door_rect.size
		shape.shape = rect
		shape.position = door_rect.get_center()
		area.add_child(shape)
		add_child(area)
		_doors.append({"area": area, "kind": kinds[i], "sign": _build_sign(door_rect, kinds[i])})


func _build_sign(door_rect: Rect2, kind: String) -> Control:
	# What waits behind this door, written on the floor in front of it.
	var info: Dictionary = RunState.ROOM_KINDS[kind]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", -4)
	box.size = Vector2(240, 60)
	box.position = Vector2(door_rect.get_center().x - 120.0, door_rect.end.y + 8.0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.z_index = 4
	for line in [[info.title, 30, info.color], [info.hint, 17, Color(0.9, 0.9, 0.88)]]:
		if line[0] == "":
			continue
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", BOSS_FONT)
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	add_child(box)
	return box


func _physics_process(_delta: float) -> void:
	# Polled instead of body_entered: a player already standing in the doorway
	# when the room clears still leaves, and since the room is PAUSABLE this
	# waits until the upgrade picker has closed.
	if not _exit_open:
		return
	for door in _doors:
		if player in door.area.get_overlapping_bodies():
			_leave_through(door.kind)
			return


func _set_exit_open(open: bool) -> void:
	_exit_open = open
	var door: TileMapLayer = layout.door_layer
	var tint: Color = layout.tint
	if not open:
		door.self_modulate = Color(tint.r * LOCKED_DIM, tint.g * LOCKED_DIM, tint.b * LOCKED_DIM, 1.0)
		for d in _doors:
			d.sign.modulate.a = 0.45
		return
	# Brighten and pulse so the open exit is easy to spot, with a light.
	door.self_modulate = tint
	for i in _doors.size():
		_doors[i].sign.create_tween().tween_property(_doors[i].sign, "modulate:a", 1.0, 0.4)
		var door_rect: Rect2 = layout.door_rects[i]
		Visuals.add_light(self, door_rect.get_center() + Vector2(0, -8), RunState.ROOM_KINDS[_doors[i].kind].color, 260.0, 1.1, true)
	Sfx.play("door_open", Vector2.INF, false)
	var pulse := door.create_tween().set_loops()
	pulse.tween_property(door, "self_modulate", tint * 1.35, 0.6).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(door, "self_modulate", tint, 0.6).set_trans(Tween.TRANS_SINE)


func _spawn_enemies() -> void:
	# Rooms start small and grow: floor 1 is 2, 4, then 5 enemies; floor 3 is
	# 6, 8, then 9. Only FIRST_WAVE of them are in the room at the start.
	var total: int = RunState.floor_index * 2 + [0, 2, 3, 3][clampi(RunState.room_index - 1, 0, 3)]
	match RunState.room_kind:
		"champion":
			total = RunState.floor_index  # the champion is the main fight
		"elite":
			total = RunState.floor_index + 2
			_elites_to_spawn = RunState.floor_index
		"survival":
			total = 2  # _run_survival brings in the rest
	_enemies_left += total
	var first := mini(total, FIRST_WAVE)
	_waiting = total - first
	_spawn_wave(first)


func _spawn_wave(count: int) -> void:
	var floor_i: int = RunState.floor_index
	var room_i: int = RunState.room_index
	var weights: Array = ENEMY_WEIGHTS[clampi(floor_i - 1, 0, ENEMY_WEIGHTS.size() - 1)]
	if floor_i == 1 and room_i == 1:
		weights = FIRST_ROOM_WEIGHTS  # learn the basics on plain warriors
	var hp_mult := 1.0 + 0.15 * (floor_i - 1) + 0.05 * (room_i - 1)
	_spawn_points.clear()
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
		if _elites_to_spawn > 0 and enemy.has_method("make_elite"):
			_elites_to_spawn -= 1
			enemy.make_elite()
		enemy.died.connect(_on_enemy_died)
		_summon(enemy, i * SUMMON_STAGGER)


func _summon(enemy: Node2D, delay: float) -> void:
	# Hide and freeze the enemy behind a rune circle, then pop it in.
	# PROCESS_MODE_DISABLED also takes its collision out of the physics space,
	# so it can't hurt or be hurt before it appears.
	var final_scale := enemy.scale
	enemy.visible = false
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var circle := Node2D.new()
	circle.set_script(SUMMON_CIRCLE)
	circle.set("duration", SUMMON_TIME + delay)
	if enemy.get_script() == SHAMAN_SCRIPT:
		circle.set("color", Color(0.75, 0.45, 1.0))
	add_child(circle)
	circle.global_position = enemy.global_position
	# Bind the instance id, not the node: if the enemy is freed first (killed,
	# or the room unloads) a captured node reference would log an error.
	var timer := get_tree().create_timer(SUMMON_TIME + delay, false)
	timer.timeout.connect(_appear.bind(enemy.get_instance_id(), final_scale))


func _appear(enemy_id: int, final_scale: Vector2) -> void:
	var enemy := instance_from_id(enemy_id) as Node2D
	if enemy == null or not is_instance_valid(enemy):
		return
	enemy.visible = true
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.scale = final_scale * 0.3
	enemy.create_tween().tween_property(enemy, "scale", final_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Juice.dust_puff(enemy.global_position, 8)


func _pick_enemy(weights: Array) -> PackedScene:
	var scenes: Array[PackedScene] = [WARRIOR, GOBLIN, LIZARD, SHIELD_KNIGHT, SHAMAN]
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
	var start: Vector2 = to_local(player.global_position)  # later waves: where they are now
	for attempt in 60:
		var p := Vector2(_rng.randf_range(3, size.x - 3), _rng.randf_range(5, size.y - 4)) * RoomBuilder.TILE
		if p.distance_to(start) < MIN_SPAWN_DISTANCE or not RoomBuilder.body_fits(p, size, layout.pillars, layout.blocks):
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


func _spawn_boss() -> void:
	var def: Dictionary = MINI_BOSSES[clampi(RunState.floor_index - 1, 0, MINI_BOSSES.size() - 1)]
	var scene: PackedScene = {"goblin": GOBLIN, "lizard": LIZARD, "warrior": WARRIOR}[def.scene]
	_boss = scene.instantiate() as CharacterBody2D
	_boss.collision_mask |= 1
	enemies_node.add_child(_boss)
	# Top centre, below the door: the far side of the room from the player.
	var size: Vector2i = layout.size
	var spot := Vector2(size.x * 0.5, 7.0) * RoomBuilder.TILE
	# Scattered pillars can sit there; step sideways/down until the body fits.
	for i in 24:
		var candidate := spot + Vector2((i % 2 * 2 - 1) * (i / 2) * 48.0, (i / 8) * 64.0)
		if RoomBuilder.body_fits(candidate, size, layout.pillars, layout.blocks):
			spot = candidate
			break
	_boss.global_position = to_global(spot)
	_boss.spawn_point = _boss.global_position
	# Same floor damage scaling as normal enemies, then the champion multiplier
	# (make_mini_boss sets HP directly, so the HP part of scale_stats is unused).
	_boss.scale_stats(1.0, 1.0 + 0.10 * (RunState.floor_index - 1))
	_boss.make_mini_boss(def.title, def.hp, def.dmg)
	# _on_boss_died first: it clears _boss, so the objective update that
	# _on_enemy_died sends already counts the remaining adds.
	_boss.died.connect(_on_boss_died)
	_boss.died.connect(_on_enemy_died)
	_enemies_left += 1
	_summon(_boss, 0.4)
	_build_boss_bar(def.title)
	Music.play("boss", 0.8)
	Sfx.play.call_deferred("champion_horn", Vector2.INF, false)
	Juice.text_popup.call_deferred(_boss.global_position + Vector2(0, -40), def.title, Color(1.0, 0.7, 0.2))


func _build_boss_bar(title: String) -> void:
	_boss_ui = CanvasLayer.new()
	_boss_ui.layer = 5
	add_child(_boss_ui)
	var box := VBoxContainer.new()
	# Bottom centre: the top of the screen holds the HUD objective and kill counter.
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -360
	box.offset_right = 360
	box.offset_top = -110
	box.offset_bottom = -30
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_ui.add_child(box)

	var name_label := Label.new()
	name_label.text = title
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_override("font", BOSS_FONT)
	name_label.add_theme_font_size_override("font_size", 40)
	name_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 8)
	box.add_child(name_label)

	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(720, 22)
	_boss_bar.show_percentage = false
	_boss_bar.max_value = _boss.max_hitpoints
	_boss_bar.value = _boss.hitpoints
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.05, 0.05, 0.9)
	bg.border_color = Color(0.0, 0.0, 0.0)
	bg.set_border_width_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.75, 0.12, 0.1)
	_boss_bar.add_theme_stylebox_override("background", bg)
	_boss_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_boss_bar)
	_boss.enraged.connect(func() -> void: fill.bg_color = Color(1.0, 0.35, 0.1))


func _process(delta: float) -> void:
	if _survive_left > 0.0:
		_run_survival(delta)
	if _boss_bar and is_instance_valid(_boss):
		_boss_bar.value = _boss.hitpoints


func _on_boss_died(_pos: Vector2) -> void:
	RunState.bonus_pick = true  # the upgrade pick for this room is rare+
	if is_instance_valid(_boss_ui):
		_boss_ui.queue_free()
	_boss_bar = null
	_boss = null
	Music.play("explore", 2.0)  # still a valid node until freed (the Brute plays a death anim)


func _emit_objective() -> void:
	if is_instance_valid(_boss):
		objective_changed.emit("%s — Defeat the %s" % [RunState.room_label(), _boss.boss_title])
		return
	match RunState.room_kind:
		"treasure":
			objective_changed.emit("%s — Open the chest, or pick a door" % RunState.room_label())
			return
		"rest":
			objective_changed.emit("%s — Heal at the well, pick a door" % RunState.room_label())
			return
		"survival":
			objective_changed.emit("%s — Hold out: %d s" % [RunState.room_label(), ceili(_survive_left)])
			return
	objective_changed.emit("%s — Defeat all enemies (%d left)" % [RunState.room_label(), _enemies_left])


func _on_enemy_died(_pos: Vector2) -> void:
	_enemies_left = maxi(_enemies_left - 1, 0)
	if RunState.room_kind == "survival":
		return  # the timer ends this room, not the kill count
	if _enemies_left > 0:
		_emit_objective()
		# One left standing: bring in the next wave.
		if _waiting > 0 and _enemies_left - _waiting <= 1:
			var next := mini(_waiting, WAVE_SIZE)
			_waiting -= next
			_spawn_wave.call_deferred(next)
			Sfx.play("summon", Vector2.INF, false)
		return
	_finish_room()


func _finish_room() -> void:
	if RunState.room_kind == "elite":
		RunState.bonus_pick = true
	_set_exit_open(true)
	objective_changed.emit("%s — Room cleared! %s" % [RunState.room_label(), "Pick a door" if _doors.size() > 1 else "Take the exit"])
	room_cleared.emit.call_deferred()


func _leave_through(kind: String) -> void:
	_exit_open = false  # one trigger only
	RunState.next_kind = kind
	var game_scene := get_parent()
	if game_scene and game_scene.has_method("advance_run"):
		game_scene.call_deferred("advance_run")


# --- Room kinds ----------------------------------------------------------------

func _run_survival(delta: float) -> void:
	_survive_left -= delta
	if _survive_left <= 0.0:
		_end_survival()
		return
	var second := ceili(_survive_left)
	if second != _last_second:
		_last_second = second
		_emit_objective()
	# Keep the pressure steady: refill whenever there are fewer than the cap.
	_spawn_gap -= delta
	var missing := 2 + RunState.floor_index - _enemies_left
	if missing > 0 and _spawn_gap <= 0.0 and _survive_left > 2.0:
		_spawn_gap = SURVIVAL_SPAWN_GAP
		_enemies_left += 1
		_spawn_wave(1)


func _end_survival() -> void:
	_survive_left = 0.0
	for enemy in enemies_node.get_children():
		if enemy.state != enemy.State.DEAD:
			enemy.death()
	_burst_bones(player.position + Vector2(0, -20), 5 + 3 * RunState.floor_index)
	Music.play("explore", 2.0)
	_finish_room()


func _place_chest() -> void:
	var chest := StaticBody2D.new()
	chest.set_script(CHEST)
	chest.position = layout.centre_spot + Vector2(0, 14)
	add_child(chest)
	move_child(chest, player.get_index())  # draw under the player
	chest.opened.connect(func() -> void:
		_burst_bones(chest.position + Vector2(0, -20), 12 + 6 * RunState.floor_index)
		objective_changed.emit("%s — Chest opened! Pick a door" % RunState.room_label()))


func _place_well() -> void:
	var well := Area2D.new()
	well.set_script(HEALING_WELL)
	well.position = layout.centre_spot
	add_child(well)
	move_child(well, player.get_index())


func _burst_bones(at: Vector2, total: int) -> void:
	# Deferred: the chest is opened from inside a physics callback.
	var pieces := 6
	for i in pieces:
		var bone := Node2D.new()
		bone.set_script(BONE)
		bone.value = total / pieces + (1 if i < total % pieces else 0)
		bone.position = at + Vector2(randf_range(-14, 14), 0)
		add_child.call_deferred(bone)


func _spawn_traps() -> void:
	var traps := Node2D.new()
	traps.name = "Traps"
	add_child(traps)
	var kind: String = RunState.room_kind
	if kind == "treasure":
		# A closed ring around the chest. Neighbours rise at different times,
		# so there is always a way through.
		var centre: Vector2 = layout.centre_spot
		for x in range(-1, 2):
			for y in range(-1, 2):
				if x != 0 or y != 0:
					var beat := 0.0 if absi(x) + absi(y) == 2 else 1.4
					_add_trap(traps, centre + Vector2(x, y) * TRAP_TILES * RoomBuilder.TILE, beat)
		return
	if kind in ["rest", "champion"] or (RunState.floor_index == 1 and RunState.room_index == 1):
		return
	if kind == "fight" and _rng.randf() > TRAP_CHANCE:
		return
	var size: Vector2i = layout.size
	var used: Array[Rect2i] = []
	var wanted := _rng.randi_range(2, 3) + RunState.floor_index
	for attempt in 60:
		if used.size() >= wanted:
			break
		var at := Rect2i(_rng.randi_range(3, size.x - 8), _rng.randi_range(9, size.y - 8), TRAP_TILES, TRAP_TILES)
		if _trap_spot_free(at, used):
			used.append(at)
			_add_trap(traps, Vector2(at.position + at.size / 2) * RoomBuilder.TILE, _rng.randf_range(0.0, 2.9))


func _trap_spot_free(at: Rect2i, used: Array[Rect2i]) -> bool:
	var start := Vector2i(layout.player_start / RoomBuilder.TILE)
	if at.grow(6).has_point(start):
		return false
	for p in layout.pillars:
		if at.grow(1).intersects(Rect2i(p, Vector2i(RoomBuilder.PILLAR_W, RoomBuilder.PILLAR_H))):
			return false
	for b in layout.blocks:
		if at.grow(1).intersects(b):
			return false
	for u in used:
		if at.grow(3).intersects(u):
			return false
	return true


func _add_trap(parent: Node2D, at: Vector2, time_offset: float) -> void:
	var trap := Node2D.new()
	trap.set_script(SPIKE_TRAP)
	trap.time_offset = time_offset
	trap.position = at
	parent.add_child(trap)
