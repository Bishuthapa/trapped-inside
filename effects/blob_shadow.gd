extends Node2D

# Soft oval shadow under a character, drawn in code.

var size: Vector2 = Vector2(44, 14)


func _draw() -> void:
	# Two stacked ellipses give a cheap soft edge.
	_ellipse(size, Color(0, 0, 0, 0.18))
	_ellipse(size * 0.7, Color(0, 0, 0, 0.22))


func _ellipse(s: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * s.x * 0.5, sin(a) * s.y * 0.5))
	draw_colored_polygon(pts, color)
