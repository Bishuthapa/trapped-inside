extends CharacterBody2D

enum State {
	IDLE,
	CHASE,
	RETURN,
	ATTACK,
	DEAD
}

@export_category("Stats")
@export var speed: int = 128
@export var attack_damage: int = 30
@export var attack_speed: float = 1.0
@export var hitpoints:int = 240
@export var max_hitpoints: int = 240  # 4 light hits / one full combo (see docs/Balance.md)
@export var aggro_range: float = 650.0
@export var attack_range: float = 80.0
@export var attack_windup: float = 0.4  # warning time before the swing starts
@export var attack_rest: float = 0.6    # pause between two attacks
@export var knockback_force: float = 420.0
@export var knockback_duration: float = 0.15
@export var heart_drop_chance: float = 0.3
@export_category("Related Scenes")
@export var death_packed: PackedScene
@export var is_large_enemy: bool = false

const HEART_PICKUP_SCENE: PackedScene = preload("res://effects/heart_pickup.tscn")
const BONE_PICKUP_SCRIPT: Script = preload("res://effects/bone_pickup.gd")

# Sound names in Sfx.LIBRARY. Subclasses set their own in _init().
const HURT_VOICE_CHANCE: float = 0.45  # a cry on every hit gets tiring
var voice: String = "warrior"
var warn_sound: String = "warn_blade"
var attack_sound: String = "warrior_swing"  # "" = the subclass plays it later

var state: State = State.IDLE
var previous_state: State = State.IDLE
var _is_attacking: bool = false
var _winding_up: bool = false
var _windup_broken: bool = false  # a heavy hit cancelled the swing
var _rest_left: float = 0.0

# At most this many enemies attack at the same time; the others hold back.
# Fights stay readable instead of four swings landing at once.
const MAX_ATTACKERS: int = 2
var _knockback_velocity: Vector2 = Vector2.ZERO
var _knockback_time: float = 0.0


@onready var spawn_point: Vector2 = global_position
@onready var animation_tree: AnimationTree = get_node_or_null("AnimationTree")
@onready var health_bar: TextureProgressBar = $HealthBar

@onready var nav_agent : NavigationAgent2D = $NavigationAgent2D

var animation_playback: AnimationNodeStateMachinePlayback = null

signal died(pos: Vector2)
signal enraged()

# Mini-boss (generated rooms): set up by make_mini_boss().
const ENRAGE_HP_RATIO: float = 0.5
const ELITE_HP_MULT: float = 1.8
const ELITE_DAMAGE_MULT: float = 1.25
const ELITE_TINT: Color = Color(1.6, 1.25, 0.55)
const ENRAGE_TINT: Color = Color(1.5, 0.7, 0.7)
var is_mini_boss: bool = false
var is_elite: bool = false
var boss_title: String = ""
var _enraged: bool = false

func _ready() -> void:
	# Top-down: no floors or moving platforms (see player.gd), so enemies
	# can't ride the player or each other either.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	if animation_tree:
		animation_tree.set_active(true)
		animation_playback = animation_tree["parameters/playback"]
	hitpoints = max_hitpoints
	health_bar.max_value = max_hitpoints
	health_bar.value = hitpoints
	_setup_visuals()


func _setup_visuals() -> void:
	add_to_group("enemies")
	Visuals.give_flash_material(_visual())
	Visuals.add_shadow(self, 50.0, 15.0, -2.0)


# --- Overridable visual hooks (subclasses may replace these) ---

func _visual() -> Node2D:
	return $Sprite2D


func _attack_hitbox_on(_attack_dir: Vector2) -> void:
	# Warrior/Goblin enable HitBox via AnimationPlayer tracks; subclasses
	# without those tracks drive the hitbox here instead.
	pass


func _get_player() -> CharacterBody2D:
	var node := get_tree().get_first_node_in_group("player")
	if node is CharacterBody2D and is_instance_valid(node):
		return node
	return null


func _get_effects_node() -> Node2D:
	var node: Node = self
	while node:
		var effects := node.get_node_or_null("Effects") as Node2D
		if effects:
			return effects
		node = node.get_parent()
	return null


func scale_stats(hp_mult: float, dmg_mult: float) -> void:
	# Linear difficulty scaling, applied ONCE at spawn on top of the scene's
	# hand-tuned base stats. Multiplies, never replaces — so authored balance
	# stays the reference point. Call after the node is in the tree (its
	# _ready() has already set hitpoints = max_hitpoints and the health bar).
	max_hitpoints = int(round(max_hitpoints * hp_mult))
	hitpoints = max_hitpoints
	attack_damage = int(round(attack_damage * dmg_mult))
	if health_bar:
		health_bar.max_value = max_hitpoints
		health_bar.value = hitpoints


func configure_as_boss(extra_hp: int = 400, scale_factor: float = 1.3, extra_damage: int = 0) -> void:
	max_hitpoints += extra_hp
	hitpoints = max_hitpoints
	health_bar.max_value = max_hitpoints
	health_bar.value = hitpoints
	scale = Vector2.ONE * scale_factor
	attack_damage += extra_damage
	is_large_enemy = true


func make_mini_boss(title: String, target_hp: int, damage_mult: float, scale_factor: float = 1.5) -> void:
	# A champion version of this enemy. Call after scale_stats(); sets HP
	# directly so boss length doesn't depend on the floor's normal scaling.
	is_mini_boss = true
	boss_title = title
	max_hitpoints = target_hp
	hitpoints = max_hitpoints
	attack_damage = int(round(attack_damage * damage_mult))
	scale = Vector2.ONE * scale_factor
	is_large_enemy = true
	knockback_force *= 0.35  # hard to shove around
	heart_drop_chance = 1.0
	aggro_range = 100000.0
	health_bar.visible = false  # the room shows a big boss bar instead
	health_bar.max_value = max_hitpoints
	health_bar.value = hitpoints


func make_elite() -> void:
	# A tougher, golden version of a normal enemy (elite rooms). Call after
	# scale_stats().
	is_elite = true
	scale_stats(ELITE_HP_MULT, ELITE_DAMAGE_MULT)
	scale *= 1.25
	knockback_force *= 0.6
	heart_drop_chance = 0.6
	_visual().self_modulate = ELITE_TINT


func _enrage() -> void:
	# Half health: faster swings and movement, red tint. Subclasses extend.
	_enraged = true
	attack_speed *= 0.65
	speed = int(speed * 1.25)
	var visual := _visual()
	if visual:
		visual.self_modulate = ENRAGE_TINT
	Juice.text_popup(global_position, "Enraged!", Color(1.0, 0.35, 0.3))
	Sfx.play("enrage", global_position, false)
	enraged.emit()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(self):
		return
	if state == State.DEAD:
		return
	_rest_left = maxf(_rest_left - _delta, 0.0)

	if _knockback_time > 0.0:
		_knockback_time = maxf(_knockback_time - _delta, 0.0)
		velocity = _knockback_velocity
		move_and_slide()
		if _knockback_time <= 0.0:
			_knockback_velocity = Vector2.ZERO
		return

	var next_state: State = _determine_next_state()
	if next_state != state:
		_change_state(next_state)

	match state:
		State.IDLE:
			velocity = Vector2.ZERO
		State.CHASE, State.RETURN:
			move()
		State.ATTACK:
			velocity = Vector2.ZERO
	move_and_slide()

	if state in [State.IDLE, State.CHASE, State.RETURN]:
		if velocity.x < -0.01:
			_visual().flip_h = true
		elif velocity.x > 0.01:
			_visual().flip_h = false


func _determine_next_state() -> State:
	if _is_attacking:
		return State.ATTACK

	if distance_to_player() <= attack_range:
		return State.ATTACK if can_attack_now() else State.IDLE

	if distance_to_player() <= aggro_range:
		return State.CHASE

	if global_position.distance_to(spawn_point) > 32.0:
		return State.RETURN

	return State.IDLE


func can_attack_now() -> bool:
	if _rest_left > 0.0:
		return false
	if is_mini_boss:
		return true  # champions never wait their turn
	var busy := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != self and e._is_attacking and not e.is_mini_boss:
			busy += 1
	return busy < MAX_ATTACKERS


func _change_state(new_state: State) -> void:
	previous_state = state
	state = new_state
	update_animation()

	if state == State.ATTACK:
		attack()


func distance_to_player() -> float:
	var target_player := _get_player()
	if target_player == null:
		return INF
	return global_position.distance_to(target_player.global_position)
	
	
func attack() -> void:
	if _is_attacking or state == State.DEAD:
		return

	_is_attacking = true

	var target_player := _get_player()
	if target_player == null:
		_is_attacking = false
		return

	var player_pos: Vector2 = target_player.global_position
	var attack_dir: Vector2 = (player_pos - global_position).normalized()
	_visual().flip_h = attack_dir.x < 0 and abs(attack_dir.x) >= abs(attack_dir.y)
	if animation_tree:
		animation_tree.set("parameters/attack/BlendSpace2D/blend_position", attack_dir)
	_telegraph_attack()
	if attack_windup > 0.0:
		# Hold still and glow first. The direction is already locked, so
		# stepping aside or dashing during the warning dodges the swing.
		_winding_up = true
		_windup_broken = false
		update_animation()
		await get_tree().create_timer(attack_windup * (0.7 if _enraged else 1.0), false).timeout
		if not is_instance_valid(self) or state == State.DEAD:
			return
		_winding_up = false
		if _windup_broken:
			_end_attack()
			return
		update_animation()
	if attack_sound != "":
		Sfx.play(attack_sound, global_position)
	_attack_hitbox_on(attack_dir)

	await get_tree().create_timer(attack_speed, false).timeout
	if not is_instance_valid(self):
		return
	_end_attack()


func _end_attack() -> void:
	_is_attacking = false
	_rest_left = attack_rest * (0.6 if _enraged else 1.0)

	if state == State.DEAD:
		return

	if _get_player() == null:
		return

	var next_state: State = _state_after_attack()
	if next_state != state:
		_change_state(next_state)


func _state_after_attack() -> State:
	# Prefer returning to the previous locomotion state when still valid,
	# otherwise re-evaluate from current world conditions.
	if previous_state == State.CHASE and distance_to_player() <= aggro_range:
		return State.CHASE

	if previous_state == State.RETURN and global_position.distance_to(spawn_point) > 32.0:
		return State.RETURN

	if previous_state == State.IDLE:
		return State.IDLE

	return _determine_next_state()
	

func move() -> void:
	if state == State.CHASE:
		var target_player := _get_player()
		if target_player == null:
			return
		nav_agent.target_position = target_player.global_position
	elif state == State.RETURN:
		nav_agent.target_position = spawn_point
	var next_path_position: Vector2 = nav_agent.get_next_path_position()
	velocity =global_position.direction_to(next_path_position) * speed
	
	if nav_agent.avoidance_enabled:
		nav_agent.set_velocity(velocity)
	else:
		_on_navigation_agent_2d_velocity_computed(velocity)

func _on_navigation_agent_2d_velocity_computed(safe_velocity: Vector2) -> void:
	nav_agent.velocity = safe_velocity


func update_animation() -> void:
	if animation_playback == null:
		return
	match state:
		State.IDLE:
			animation_playback.travel("idle")
		State.CHASE:
			animation_playback.travel("run")
		State.RETURN:
			animation_playback.travel("run")
		State.ATTACK:
			animation_playback.travel("idle" if _winding_up else "attack")

func take_damage(damage_taken: int, source_pos: Vector2 = Vector2.INF) -> void:
	if state == State.DEAD:
		return
	hitpoints -= damage_taken
	hitpoints = clamp(hitpoints, 0, max_hitpoints)
	health_bar.value = hitpoints
	_apply_knockback(source_pos)
	_flash_hit()
	if hitpoints <= 0:
		death()
		return
	if is_mini_boss and not _enraged and hitpoints <= max_hitpoints * ENRAGE_HP_RATIO:
		_enrage()
	elif randf() < HURT_VOICE_CHANCE:
		_cry("hurt")


func boost_knockback(mult: float) -> void:
	# Called by the player's combo finisher right after take_damage().
	# A heavy hit also cancels an attack that is still winding up.
	if _winding_up and not is_mini_boss:
		_windup_broken = true
		Juice.text_popup(global_position, "Staggered", Color(1.0, 0.8, 0.35))
	_knockback_velocity *= mult
	_knockback_time *= 1.4


func _apply_knockback(source_pos: Vector2) -> void:
	if source_pos == Vector2.INF:
		return
	var direction := (global_position - source_pos).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	_knockback_velocity = direction * knockback_force
	_knockback_time = knockback_duration


func _flash_hit() -> void:
	var sprite := _visual()
	if sprite == null:
		return
	Visuals.flash(sprite)


func _telegraph_attack() -> void:
	# Brief yellow wind-up tint so the player can read the incoming swing.
	var sprite := _visual()
	if sprite == null:
		return
	sprite.modulate = Color(1.5, 1.35, 0.5)
	Juice.text_popup(global_position, "!", Color(1.0, 0.75, 0.2))
	Sfx.play(warn_sound, global_position)
	await get_tree().create_timer(maxf(attack_windup, 0.2), false).timeout
	if is_instance_valid(sprite):
		sprite.modulate = Color.WHITE


func _cry(kind: String) -> void:
	Sfx.play("%s_%s" % ["champion" if is_large_enemy else voice, kind], global_position)


func death() -> void:
	if state == State.DEAD:
		return

	var death_pos := global_position
	state = State.DEAD
	_cry("death")
	died.emit(death_pos)
	_register_kill()

	var death_scene: Node2D = death_packed.instantiate()
	var effects := _get_effects_node()
	if effects:
		effects.add_child(death_scene)
		death_scene.global_position = death_pos + Vector2(0.0, -32.0)
		_maybe_drop_heart(effects, death_pos)
		_drop_bones(effects, death_pos)
	else:
		push_warning("Effects node not found; could not spawn enemy death VFX.")

	_trigger_kill_hitstop()
	queue_free()


func _bone_value() -> int:
	if is_mini_boss:
		return 12 + 6 * RunState.floor_index
	if is_elite:
		return 4 + 2 * RunState.floor_index
	if is_large_enemy:
		return 6  # hand-made level bosses
	return randi_range(1, 2) + (RunState.floor_index - 1)


func _drop_bones(effects: Node2D, drop_pos: Vector2) -> void:
	# Several pickups for big rewards so the burst reads as "lots of bones".
	var total := _bone_value()
	var pieces := clampi(total / 4 + 1, 1, 6)
	for i in pieces:
		var bone := Node2D.new()
		bone.set_script(BONE_PICKUP_SCRIPT)
		bone.value = total / pieces + (1 if i < total % pieces else 0)
		bone.global_position = drop_pos + Vector2(randf_range(-12, 12), -16)
		effects.call_deferred("add_child", bone)


func _maybe_drop_heart(effects: Node2D, drop_pos: Vector2) -> void:
	if randf() >= heart_drop_chance + RunState.mod("heart_drop_bonus"):
		return
	var heart := HEART_PICKUP_SCENE.instantiate() as Area2D
	# death() runs inside the player's HitBox area_entered callback (mid
	# physics-query flush) — adding an Area2D/CollisionShape2D to the tree
	# synchronously here throws "Can't change this state while flushing
	# queries." Defer the add so it happens after the physics step ends.
	heart.global_position = drop_pos + Vector2(0.0, -16.0)
	effects.call_deferred("add_child", heart)


func _trigger_kill_hitstop() -> void:
	var juice: Node = get_node_or_null("/root/Juice")
	if juice:
		juice.kill_hitstop()


func _register_kill() -> void:
	var pd: Node = get_node_or_null("/root/PlayerData")
	if pd and pd.has_method("register_kill"):
		pd.register_kill()


func _on_hit_box_area_entered(area: Area2D) -> void:
	if area.owner and area.owner.has_method("take_damage"):
		area.owner.take_damage(attack_damage, global_position)
