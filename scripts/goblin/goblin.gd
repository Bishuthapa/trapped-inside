extends "res://scripts/enemies/enemy.gd"

# Goblin = ranged skirmisher. Keeps its distance, backs off when the player
# gets close, and throws a fireball after a short wind-up. The throw
# direction is locked when the wind-up starts, so a sidestep or dash dodges it.
# Stats live in Goblin.tscn.

const FIREBALL: Script = preload("res://effects/fireball.gd")

@export var retreat_distance: float = 190.0
@export var projectile_speed: float = 460.0
@export var throw_windup: float = 0.35

const BOSS_FAN_SPREAD: float = 0.28  # radians between projectiles


func _init() -> void:
	voice = "goblin"
	warn_sound = "warn_fire"
	attack_sound = ""  # played when the fireball leaves the hand


func _setup_visuals() -> void:
	super._setup_visuals()
	# The goblin carries a torch: a small warm flickering light.
	Visuals.add_light(self, Vector2(0, -40), Color(1.0, 0.6, 0.3), 150.0, 0.7, true)


func _determine_next_state() -> State:
	if _is_attacking:
		return State.ATTACK
	var d := distance_to_player()
	if d < retreat_distance:
		return State.CHASE  # move() turns CHASE into a retreat at close range
	if d <= attack_range:
		return State.ATTACK if can_attack_now() else State.IDLE
	if d <= aggro_range:
		return State.CHASE
	if global_position.distance_to(spawn_point) > 32.0:
		return State.RETURN
	return State.IDLE


func move() -> void:
	var target_player := _get_player()
	if state == State.CHASE and target_player and distance_to_player() < retreat_distance:
		# Path to a point away from the player; the nav agent keeps it off walls.
		var away := (global_position - target_player.global_position).normalized()
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
		nav_agent.target_position = global_position + away * 200.0
		var next_path_position: Vector2 = nav_agent.get_next_path_position()
		velocity = global_position.direction_to(next_path_position) * speed
		return
	super.move()


func _attack_hitbox_on(attack_dir: Vector2) -> void:
	await get_tree().create_timer(throw_windup).timeout
	if not is_instance_valid(self) or state == State.DEAD:
		return
	# Normal goblin: 1 projectile. Goblin Chief: a fan of 3, 5 when enraged.
	var count := 1
	if is_mini_boss:
		count = 5 if _enraged else 3
	var parent: Node = _get_effects_node()
	if parent == null:
		parent = get_parent()
	Sfx.play("fireball_throw", global_position)
	var volley := {}
	for i in count:
		var angle := (i - (count - 1) * 0.5) * BOSS_FAN_SPREAD
		var dir := attack_dir.rotated(angle)
		var projectile := Area2D.new()
		projectile.set_script(FIREBALL)
		projectile.setup(dir, projectile_speed, attack_damage)
		projectile.volley = volley
		parent.add_child(projectile)
		projectile.global_position = global_position + Vector2(0.0, -28.0) * scale.y + dir * 30.0
