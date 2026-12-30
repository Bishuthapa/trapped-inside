extends Area2D

# Slow homing orb cast by the Goblin Shaman. Turns gently towards the player,
# so a sharp sidestep or a dash shakes it off. Built entirely in code.

const SPEED: float = 230.0
const TURN_RATE: float = 1.6     # rad/s
const LIFETIME: float = 4.0
const RADIUS: float = 9.0

var _dir: Vector2 = Vector2.RIGHT
var _damage: int = 20
var _age: float = 0.0
var _done: bool = false


func setup(direction: Vector2, damage: int) -> void:
	_dir = direction.normalized()
	_damage = damage


func _ready() -> void:
	collision_layer = 0
	collision_mask = 33  # walls (1) + player hurtbox (32), like the arrows
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	var light := Visuals.add_light(self, Vector2.ZERO, Color(0.8, 0.45, 1.0), 90.0, 0.9)
	light.shadow_enabled = false
	z_index = 20


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	if _age > LIFETIME:
		_pop()
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var want := (player.global_position + Vector2(0, -28) - global_position).normalized()
		var angle := _dir.angle_to(want)
		_dir = _dir.rotated(clampf(angle, -TURN_RATE * delta, TURN_RATE * delta))
	global_position += _dir * SPEED * delta
	queue_redraw()


func _draw() -> void:
	var pulse := 1.0 + sin(_age * 14.0) * 0.12
	draw_circle(Vector2.ZERO, RADIUS * 1.8 * pulse, Color(0.7, 0.35, 1.0, 0.25))
	draw_circle(Vector2.ZERO, RADIUS * pulse, Color(0.85, 0.6, 1.0, 0.9))
	draw_circle(Vector2.ZERO, RADIUS * 0.45, Color(1, 1, 1, 0.95))


func _on_area_entered(area: Area2D) -> void:
	if _done:
		return
	var owner_node: Node = area.owner
	if owner_node == null or not owner_node.is_in_group("player") or not owner_node.has_method("take_damage"):
		return
	owner_node.take_damage(_damage, global_position)
	_pop()


func _on_body_entered(body: Node2D) -> void:
	if _done or body.is_in_group("player"):
		return
	_pop()  # hit a wall or pillar


func _pop() -> void:
	_done = true
	Sfx.play("orb_hit", global_position)
	Juice.hit_burst(global_position, Vector2.ZERO, Color(0.8, 0.5, 1.0), 10)
	queue_free()
