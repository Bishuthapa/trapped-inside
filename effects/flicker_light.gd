extends PointLight2D

# Candle/torch flicker: small random energy and scale wobble around the
# values the light was created with.

var _base_energy: float
var _base_scale: float
var _t: float
var _speed: float


func _ready() -> void:
	_base_energy = energy
	_base_scale = texture_scale
	_t = randf() * 100.0
	_speed = randf_range(7.0, 11.0)


func _process(delta: float) -> void:
	_t += delta * _speed
	var n := sin(_t) * 0.5 + sin(_t * 2.3 + 1.7) * 0.3 + sin(_t * 5.1) * 0.2
	energy = _base_energy * (1.0 + n * 0.12)
	texture_scale = _base_scale * (1.0 + n * 0.04)
