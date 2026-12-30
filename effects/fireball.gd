extends Area2D

# Fireball a goblin throws from its torch. Flies straight, so a sidestep or a
# dash dodges it. Built entirely in code, like the Shaman's orb.

const RADIUS: float = 10.0
const LIFETIME: float = 3.0
const TAIL_POINTS: int = 9

# Fireballs thrown together (the Goblin Chief's fan) share one dictionary, so
# a volley damages the player at most once, even point-blank.
var volley: Dictionary = {}

var _dir: Vector2 = Vector2.RIGHT
var _speed: float = 420.0
var _damage: int = 20
var _age: float = 0.0
var _done: bool = false
var _tail: Array[Vector2] = []  # recent positions, newest first


func setup(direction: Vector2, speed: float, damage: int) -> void:
	_dir = direction.normalized()
	_speed = speed
	_damage = damage


func _ready() -> void:
	collision_layer = 0
	collision_mask = 33  # walls (1) + player hurtbox (32)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	Visuals.add_light(self, Vector2.ZERO, Color(1.0, 0.55, 0.2), 100.0, 0.9)
	z_index = 20


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age > LIFETIME:
		_pop()
		return
	_tail.push_front(global_position)
	if _tail.size() > TAIL_POINTS:
		_tail.pop_back()
	global_position += _dir * _speed * delta
	queue_redraw()


func _draw() -> void:
	for i in range(_tail.size() - 1, -1, -1):
		var fade := 1.0 - float(i + 1) / (TAIL_POINTS + 1)
		draw_circle(to_local(_tail[i]), RADIUS * 0.95 * fade, Color(1.0, 0.35, 0.08, 0.5 * fade))
	var pulse := 1.0 + sin(_age * 30.0) * 0.1
	draw_circle(Vector2.ZERO, RADIUS * 1.15 * pulse, Color(1.0, 0.4, 0.1))
	draw_circle(Vector2.ZERO, RADIUS * 0.8 * pulse, Color(1.3, 0.8, 0.25))
	draw_circle(_dir * 2.0, RADIUS * 0.42, Color(1.4, 1.3, 0.9))


func _on_area_entered(area: Area2D) -> void:
	if _done:
		return
	var target: Node = area.owner
	if target == null or not target.is_in_group("player") or not target.has_method("take_damage"):
		return
	if not volley.get("hit", false):
		volley["hit"] = true
		target.take_damage(_damage, global_position)
	_pop()


func _on_body_entered(body: Node2D) -> void:
	if _done or body.is_in_group("player"):
		return
	_pop()  # hit a wall, pillar or crate


func _pop() -> void:
	_done = true
	Sfx.play("fireball_hit", global_position)
	Juice.hit_burst(global_position, -_dir, Color(1.0, 0.55, 0.2), 8)
	queue_free()
