extends "res://scripts/enemies/enemy.gd"

# Shield Knight: a slow, heavy warrior that blocks every hit from the front.
# It turns slowly, so circle it or dash past it and strike from behind. Heavy
# hits (combo finisher, perfect-dodge empowered hit) smash the guard and
# stagger it, leaving it open for a few seconds.
#
# The player calls receive_hit(damage, source_pos, heavy) instead of
# take_damage so the knight knows whether a hit can break its guard.

const TURN_SPEED: float = 2.4          # rad/s; slow enough to get behind it
const GUARD_BREAK_TIME: float = 2.5
const BLOCK_ARC_DOT: float = 0.1       # > 0 means "in front of the shield"
const SHIELD_TINT_BROKEN: Color = Color(1.25, 1.1, 0.8)

var last_hit_blocked: bool = false
var last_damage_taken: int = 0  # what receive_hit actually dealt (0 if blocked)
var _facing: Vector2 = Vector2.RIGHT
var _guard_broken_left: float = 0.0


func _init() -> void:
	voice = "knight"
	warn_sound = "warn_blade"
	attack_sound = "knight_swing"


func _ready() -> void:
	super._ready()
	# Steel-grey palette over the red Warrior sprite.
	Visuals.set_palette(_visual(), 0.95, 0.6, 0.18, 0.75, 0.12)


func _physics_process(delta: float) -> void:
	if _guard_broken_left > 0.0:
		_guard_broken_left -= delta
		if _guard_broken_left <= 0.0:
			_visual().self_modulate = _normal_tint()
			Juice.text_popup(global_position, "Guard up", Color(0.75, 0.8, 0.9))
	# Turn the shield slowly towards the player.
	var player := _get_player()
	if player and state != State.DEAD:
		var want := (player.global_position - global_position).normalized()
		if want != Vector2.ZERO:
			var angle := _facing.angle_to(want)
			var step := clampf(angle, -TURN_SPEED * delta, TURN_SPEED * delta)
			_facing = _facing.rotated(step)
	super._physics_process(delta)
	# Face the shield direction, not the movement direction (but let an
	# attack face where it swings).
	if state != State.DEAD and not _is_attacking:
		_visual().flip_h = _facing.x < 0.0


func _normal_tint() -> Color:
	if _enraged:
		return ENRAGE_TINT
	return ELITE_TINT if is_elite else Color.WHITE


func receive_hit(damage_taken: int, source_pos: Vector2, heavy: bool) -> void:
	last_hit_blocked = false
	last_damage_taken = 0
	if state == State.DEAD:
		return
	var guarding := _guard_broken_left <= 0.0
	var from_front := source_pos != Vector2.INF and _facing.dot((source_pos - global_position).normalized()) > BLOCK_ARC_DOT
	if guarding and from_front:
		if heavy:
			_break_guard()
			last_damage_taken = int(damage_taken * 0.5)
			take_damage(last_damage_taken, source_pos)
			return
		last_hit_blocked = true
		_block_feedback(source_pos)
		return
	last_damage_taken = damage_taken
	take_damage(damage_taken, source_pos)


func _break_guard() -> void:
	_guard_broken_left = GUARD_BREAK_TIME
	_visual().self_modulate = SHIELD_TINT_BROKEN
	Juice.text_popup(global_position, "Guard broken!", Color(1.0, 0.8, 0.35))
	Sfx.play("guard_break", global_position)
	Juice.hit_burst(global_position, _facing, Color(1.0, 0.85, 0.5), 18)
	# Staggered: drop the current attack and stand still briefly.
	_knockback_velocity = -_facing * 260.0
	_knockback_time = 0.25


func _block_feedback(source_pos: Vector2) -> void:
	Juice.text_popup(global_position, "Blocked", Color(0.7, 0.8, 0.95))
	Sfx.play("block", global_position)
	Juice.hit_burst(global_position + _facing * 20.0, -_facing, Color(0.85, 0.9, 1.0), 8)
	# Push the attacker back a little so blocks feel solid.
	var player := _get_player()
	if player and player.has_method("_apply_knockback"):
		player._apply_knockback(global_position)


func _bone_value() -> int:
	return super._bone_value() + 2  # tougher enemy, slightly better reward
