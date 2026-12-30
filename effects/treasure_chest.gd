extends StaticBody2D

# The prize of a treasure room. Hit it once with the sword to open it.
# It is in the "breakable" group, so the player's sword treats it like a crate.

signal opened()

const SHEET: Texture2D = preload("res://assets/tilesets/Objects.png")
const CLOSED: Rect2 = Rect2(151, 20, 19, 18)
const OPEN: Rect2 = Rect2(183, 24, 19, 14)
const PIXEL_SCALE: float = 3.0

var _sprite: Sprite2D
var _is_open: bool = false


func _ready() -> void:
	add_to_group("breakable")
	collision_layer = 1
	collision_mask = 0
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.region_enabled = true
	_sprite.centered = false
	_sprite.scale = Vector2.ONE * PIXEL_SCALE
	_sprite.self_modulate = Color(1.25, 1.2, 1.2)
	add_child(_sprite)
	_show_region(CLOSED)
	_add_box(self, Vector2(50, 26))
	var hurt := Area2D.new()
	hurt.collision_layer = 16
	hurt.collision_mask = 0
	add_child(hurt)
	hurt.owner = self
	_add_box(hurt, Vector2(60, 44))
	Visuals.add_light(self, Vector2(0, -20), Color(1.0, 0.8, 0.35), 150.0, 1.0, true)


func _add_box(parent: Node2D, size: Vector2) -> void:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = Vector2(0, -size.y * 0.5)
	parent.add_child(shape)


func _show_region(region: Rect2) -> void:
	_sprite.region_rect = region
	_sprite.position = Vector2(-region.size.x * 0.5, -region.size.y) * PIXEL_SCALE


func take_damage(_amount: int, _source_pos: Vector2 = Vector2.INF) -> void:
	if _is_open:
		return
	_is_open = true
	_show_region(OPEN)
	Sfx.play("chest_open", Vector2.INF, false)
	Juice.hit_burst(global_position + Vector2(0, 10), Vector2.UP, Color(1.0, 0.85, 0.35), 24)
	opened.emit()
