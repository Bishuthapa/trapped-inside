extends StaticBody2D

# A crate or pot. One sword hit breaks it: it swaps to its
# broken picture, throws splinters and sometimes drops a bone or a heart.
# Set up by RoomDresser before it enters the tree.

const SHEET: Texture2D = preload("res://assets/tilesets/decorative.png")
const HEART: PackedScene = preload("res://effects/heart_pickup.tscn")
const BONE: Script = preload("res://effects/bone_pickup.gd")
const BONE_CHANCE: float = 0.35
const HEART_CHANCE: float = 0.06

var whole: Rect2
var broken: Rect2
var tint: Color = Color.WHITE
var break_sound: String = "break_wood"
var pixel_scale: float = 2.0

var _sprite: Sprite2D
var _is_broken: bool = false


func _ready() -> void:
	add_to_group("breakable")
	collision_layer = 1
	collision_mask = 0
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.region_enabled = true
	_sprite.centered = false
	_sprite.scale = Vector2.ONE * pixel_scale
	_sprite.self_modulate = tint
	add_child(_sprite)
	_show_region(whole)

	var radius := whole.size.x * pixel_scale * 0.42
	_add_circle(self, radius)

	# The player's sword looks for hurtboxes on layer 16 and calls
	# take_damage() on the hurtbox's owner.
	var hurt := Area2D.new()
	hurt.collision_layer = 16
	hurt.collision_mask = 0
	add_child(hurt)
	hurt.owner = self
	_add_circle(hurt, radius * 1.25)


func _add_circle(parent: Node2D, radius: float) -> void:
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	shape.position = Vector2(0, -radius)
	parent.add_child(shape)


func _show_region(region: Rect2) -> void:
	# Origin is the middle of the base, so whole and broken line up.
	_sprite.region_rect = region
	_sprite.position = Vector2(-region.size.x * 0.5, -region.size.y) * pixel_scale


func take_damage(_amount: int, source_pos: Vector2 = Vector2.INF) -> void:
	if _is_broken:
		return
	_is_broken = true
	_show_region(broken)
	z_index = 0
	var away := Vector2.UP if source_pos == Vector2.INF else (global_position - source_pos).normalized()
	Juice.hit_burst(global_position + Vector2(0, 16), away, Color(0.75, 0.6, 0.45), 12)
	Sfx.play(break_sound, global_position)
	# Called from a physics callback: change collision and add pickups deferred.
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
		elif child is Area2D:
			child.set_deferred("monitorable", false)
	_drop.call_deferred()


func _drop() -> void:
	var roll := randf()
	if roll < HEART_CHANCE:
		var heart := HEART.instantiate() as Node2D
		get_parent().add_child(heart)
		heart.global_position = global_position + Vector2(0, -10)
	elif roll < HEART_CHANCE + BONE_CHANCE:
		var bone := Node2D.new()
		bone.set_script(BONE)
		get_parent().add_child(bone)
		bone.global_position = global_position + Vector2(0, -10)
