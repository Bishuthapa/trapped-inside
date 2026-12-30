extends Node2D

# A bone dropped by a defeated enemy. Bones are the meta currency: collected
# during a run (RunState.bones_this_run) and banked into the save when the
# run ends, then spent at the Camp. Drawn in code, so no texture is needed.
# Pops out, then flies to the player once they are close.

const MAGNET_RANGE: float = 170.0
const COLLECT_RANGE: float = 26.0
const FLY_SPEED: float = 620.0
const LIFETIME: float = 25.0

var value: int = 1
var _velocity: Vector2
var _age: float = 0.0
var _magnet: bool = false


func _ready() -> void:
	add_to_group("bones")
	z_index = 5
	# Small random burst so several bones fan out instead of stacking.
	_velocity = Vector2.from_angle(randf_range(-PI, 0.0)) * randf_range(90.0, 180.0)
	scale = Vector2.ONE * (1.25 if value >= 5 else 1.0)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var target := player.global_position + Vector2(0, -24)
		var d := global_position.distance_to(target)
		if d < COLLECT_RANGE and _age > 0.25:
			_collect()
			return
		if d < MAGNET_RANGE and _age > 0.35:
			_magnet = true
		if _magnet:
			global_position = global_position.move_toward(target, FLY_SPEED * delta)
			queue_redraw()
			return
	# Pop-out drift with friction.
	global_position += _velocity * delta
	_velocity = _velocity.move_toward(Vector2.ZERO, 420.0 * delta)
	queue_redraw()


func attract() -> void:
	# Room cleared: every bone on the floor flies to the player.
	_magnet = true
	_age = maxf(_age, 0.4)


func _collect() -> void:
	var added: int = RunState.add_bones(value)
	Juice.text_popup(global_position + Vector2(0, 60), "+%d bones" % added, Color(0.95, 0.92, 0.8))
	Sfx.play("bone_pickup", global_position)
	queue_free()


func _draw() -> void:
	# Bob gently; a soft glow ring makes them readable on dark floors.
	var bob := sin(_age * 6.0) * 2.0 if not _magnet else 0.0
	var o := Vector2(0, bob)
	draw_circle(o, 11.0, Color(1.0, 0.95, 0.7, 0.18))
	var bone := Color(0.96, 0.93, 0.84)
	var shade := Color(0.55, 0.5, 0.42)
	# Shaft rotated 30°.
	var dir := Vector2.from_angle(deg_to_rad(-30)) * 6.0
	var perp := dir.orthogonal().normalized() * 2.0
	draw_colored_polygon(PackedVector2Array([o - dir + perp, o + dir + perp, o + dir - perp, o - dir - perp]), bone)
	for end in [o - dir, o + dir]:
		draw_circle(end + perp * 0.9, 2.6, bone)
		draw_circle(end - perp * 0.9, 2.6, bone)
	draw_line(o - dir - perp, o + dir - perp, shade, 1.0)
