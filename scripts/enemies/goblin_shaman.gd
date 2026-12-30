extends "res://scripts/goblin/goblin.gd"

# Goblin Shaman: a purple goblin that keeps its distance like a normal goblin
# but casts slow homing orbs, and every few seconds heals the enemies around
# it. Fragile: kill it first.

const ORB_SCRIPT: Script = preload("res://effects/magic_orb.gd")
const HEAL_INTERVAL: float = 5.0
const HEAL_RADIUS: float = 280.0
const HEAL_AMOUNT: int = 35

var _heal_left: float = 2.5


func _init() -> void:
	super._init()
	voice = "shaman"
	warn_sound = "warn_magic"


func _ready() -> void:
	super._ready()
	Visuals.set_palette(_visual(), 0.95, 0.78, 1.0, 1.05, 0.12)


func _setup_visuals() -> void:
	super._setup_visuals()
	# A violet glow instead of the torch's orange (the torch light was added by super).
	for child in get_children():
		if child is PointLight2D:
			child.color = Color(0.75, 0.45, 1.0)


func _physics_process(delta: float) -> void:
	if state != State.DEAD:
		_heal_left -= delta
		if _heal_left <= 0.0:
			_heal_left = HEAL_INTERVAL
			_heal_pulse()
	super._physics_process(delta)


func _heal_pulse() -> void:
	var healed := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.state == State.DEAD:
			continue
		if e.global_position.distance_to(global_position) > HEAL_RADIUS:
			continue
		if e.hitpoints >= e.max_hitpoints:
			continue
		e.hitpoints = mini(e.hitpoints + HEAL_AMOUNT, e.max_hitpoints)
		e.health_bar.value = e.hitpoints
		Juice.text_popup(e.global_position, "+%d" % HEAL_AMOUNT, Color(0.45, 1.0, 0.55))
		healed += 1
	if healed > 0:
		Sfx.play("shaman_heal", global_position)
		Juice.hit_burst(global_position, Vector2.ZERO, Color(0.55, 1.0, 0.6), 20)


func _attack_hitbox_on(attack_dir: Vector2) -> void:
	await get_tree().create_timer(throw_windup).timeout
	if not is_instance_valid(self) or state == State.DEAD:
		return
	Sfx.play("orb_cast", global_position)
	var orb := Area2D.new()
	orb.set_script(ORB_SCRIPT)
	orb.setup(attack_dir, attack_damage)
	var parent: Node = _get_effects_node()
	if parent == null:
		parent = get_parent()
	parent.add_child(orb)
	orb.global_position = global_position + Vector2(0, -34) + attack_dir * 26.0


func _bone_value() -> int:
	return super._bone_value() + 2
