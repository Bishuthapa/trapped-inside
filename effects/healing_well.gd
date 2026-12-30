extends Area2D

# The heart of a rest room: step into the water once to recover health.
# It stays full if the player walks in unhurt.

const SHEET: Texture2D = preload("res://assets/tilesets/mainlevbuild.png")
const BASIN: Rect2 = Rect2(624, 384, 64, 64)
const HEAL_RATIO: float = 0.6
const GLOW: Color = Color(0.35, 1.0, 0.7)

var _used: bool = false
var _water: Sprite2D
var _light: PointLight2D
var _pool: Node2D  # the water surface, drains when used
var _bubbles: CPUParticles2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1  # player body
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 48.0
	shape.shape = circle
	add_child(shape)
	_water = Sprite2D.new()
	_water.texture = SHEET
	_water.region_enabled = true
	_water.region_rect = BASIN
	_water.scale = Vector2.ONE * 2.0
	_water.self_modulate = Color(2.2, 5.0, 4.2)
	add_child(_water)
	_pool = Node2D.new()
	add_child(_pool)
	for part in [[Vector2.ZERO, 34.0], [Vector2(-32, 0), 22.0], [Vector2(32, 0), 22.0], [Vector2(0, -32), 22.0], [Vector2(0, 32), 22.0]]:
		var water := Polygon2D.new()
		var points := PackedVector2Array()
		for i in 20:
			points.append(part[0] + Vector2.from_angle(TAU * i / 20.0) * part[1])
		water.polygon = points
		water.color = Color(0.05, 0.27, 0.25)
		_pool.add_child(water)
	_light = Visuals.add_light(self, Vector2.ZERO, GLOW, 230.0, 1.3, true)
	_bubbles = CPUParticles2D.new()
	_bubbles.amount = 14
	_bubbles.lifetime = 1.4
	_bubbles.preprocess = 1.4
	_bubbles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 34.0
	_bubbles.direction = Vector2.UP
	_bubbles.spread = 8.0
	_bubbles.gravity = Vector2.ZERO
	_bubbles.initial_velocity_min = 14.0
	_bubbles.initial_velocity_max = 34.0
	_bubbles.scale_amount_min = 2.0
	_bubbles.scale_amount_max = 4.0
	_bubbles.color = Color(0.6, 1.5, 1.1, 0.8)
	add_child(_bubbles)


func _physics_process(_delta: float) -> void:
	# Polled, so a player who gets hurt while standing here is still healed.
	if _used:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and PlayerData.hitpoints < PlayerData.max_hp:
			_use(body)
			return


func _use(body: Node2D) -> void:
	_used = true
	var before: int = PlayerData.hitpoints
	PlayerData.heal(int(PlayerData.max_hp * HEAL_RATIO))
	Juice.text_popup(body.global_position, "+%d HP" % (PlayerData.hitpoints - before), Color(0.5, 1.0, 0.7))
	Sfx.play("heal", Vector2.INF, false)
	_bubbles.emitting = false
	_pool.create_tween().tween_property(_pool, "modulate:a", 0.0, 0.8)
	_light.queue_free()
	_water.create_tween().tween_property(_water, "self_modulate", Color(1.6, 1.6, 1.7), 0.8)
