extends Node2D

# Glowing rune circle drawn where an enemy is about to appear. Grows in,
# spins, then fades once the enemy has spawned. Purely visual.

var color: Color = Color(1.0, 0.35, 0.25)
var duration: float = 0.8
var _t: float = 0.0


func _ready() -> void:
	z_index = -1  # on the floor, under characters


func _process(delta: float) -> void:
	_t += delta
	if _t > duration + 0.35:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var grow := clampf(_t / (duration * 0.6), 0.0, 1.0)
	var fade := 1.0 - clampf((_t - duration) / 0.35, 0.0, 1.0)
	var r := 34.0 * (0.4 + 0.6 * grow)
	var c := Color(color.r, color.g, color.b, 0.75 * fade)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, c, 2.5, true)
	draw_arc(Vector2.ZERO, r * 0.7, 0.0, TAU, 32, Color(c.r, c.g, c.b, c.a * 0.6), 1.5, true)
	# Six rune ticks spinning around the ring.
	for i in 6:
		var a := _t * 2.5 + TAU * i / 6.0
		var dir := Vector2.from_angle(a)
		draw_line(dir * r * 0.75, dir * r * 1.05, c, 2.0, true)
	draw_circle(Vector2.ZERO, r * 0.9, Color(c.r, c.g, c.b, 0.12 * fade))
