extends Node

# Central sound effect player. Add a sound once to LIBRARY, then play it from
# anywhere with Sfx.play("name") or Sfx.play("name", global_position) for
# positional audio. Players are parented here, so a sound keeps playing even
# if the node that triggered it is freed on the same frame (e.g. a dying enemy).

const BUS: String = "sfx"
const MIN_GAP_MS: int = 50  # the same sound twice at once is just louder, not better
const PITCH_JITTER: float = 0.08  # +/- random pitch so repeated hits don't sound robotic

# Built by tools/build_audio.py; sources in docs/CREDITS.md.
# An Array picks a random variant each time.
const LIBRARY: Dictionary = {
	# Player
	"sword_swing": [preload("res://assets/audio/sfx/sword_swing_0.ogg"), preload("res://assets/audio/sfx/sword_swing_1.ogg"), preload("res://assets/audio/sfx/sword_swing_2.ogg")],
	"sword_heavy": preload("res://assets/audio/sfx/sword_heavy.ogg"),
	"hit": [preload("res://assets/audio/sfx/hit_0.ogg"), preload("res://assets/audio/sfx/hit_1.ogg"), preload("res://assets/audio/sfx/hit_2.ogg")],
	"hit_large": preload("res://assets/audio/sfx/hit_large.ogg"),
	"crit": preload("res://assets/audio/sfx/crit.ogg"),
	"kill": preload("res://assets/audio/sfx/kill.ogg"),
	"hurt": [preload("res://assets/audio/sfx/hurt_0.ogg"), preload("res://assets/audio/sfx/hurt_1.ogg")],
	"player_death": preload("res://assets/audio/sfx/player_death.ogg"),
	"dash": preload("res://assets/audio/sfx/dash.ogg"),
	"perfect_dodge": preload("res://assets/audio/sfx/perfect_dodge.ogg"),
	"footstep": [preload("res://assets/audio/sfx/footstep_0.ogg"), preload("res://assets/audio/sfx/footstep_1.ogg"), preload("res://assets/audio/sfx/footstep_2.ogg"), preload("res://assets/audio/sfx/footstep_3.ogg"), preload("res://assets/audio/sfx/footstep_4.ogg")],
	# Enemy attacks: a warning, then the attack
	"warn_blade": preload("res://assets/audio/sfx/warn_blade.ogg"),
	"warn_fire": preload("res://assets/audio/sfx/warn_fire.ogg"),
	"warn_magic": preload("res://assets/audio/sfx/warn_magic.ogg"),
	"warrior_swing": preload("res://assets/audio/sfx/warrior_swing.ogg"),
	"knight_swing": preload("res://assets/audio/sfx/knight_swing.ogg"),
	"fireball_throw": preload("res://assets/audio/sfx/fireball_throw.ogg"),
	"fireball_hit": preload("res://assets/audio/sfx/fireball_hit.ogg"),
	"orb_cast": preload("res://assets/audio/sfx/orb_cast.ogg"),
	"orb_hit": preload("res://assets/audio/sfx/orb_hit.ogg"),
	"shaman_heal": preload("res://assets/audio/sfx/shaman_heal.ogg"),
	"block": [preload("res://assets/audio/sfx/block_0.ogg"), preload("res://assets/audio/sfx/block_1.ogg"), preload("res://assets/audio/sfx/block_2.ogg")],
	"guard_break": preload("res://assets/audio/sfx/guard_break.ogg"),
	# Enemy voices: "<voice>_hurt" and "<voice>_death" (see enemy.gd)
	"goblin_hurt": [preload("res://assets/audio/sfx/goblin_hurt_0.ogg"), preload("res://assets/audio/sfx/goblin_hurt_1.ogg"), preload("res://assets/audio/sfx/goblin_hurt_2.ogg")],
	"goblin_death": [preload("res://assets/audio/sfx/goblin_death_0.ogg"), preload("res://assets/audio/sfx/goblin_death_1.ogg")],
	"warrior_hurt": [preload("res://assets/audio/sfx/warrior_hurt_0.ogg"), preload("res://assets/audio/sfx/warrior_hurt_1.ogg")],
	"warrior_death": [preload("res://assets/audio/sfx/warrior_death_0.ogg"), preload("res://assets/audio/sfx/warrior_death_1.ogg")],
	"knight_hurt": [preload("res://assets/audio/sfx/knight_hurt_0.ogg"), preload("res://assets/audio/sfx/knight_hurt_1.ogg")],
	"knight_death": preload("res://assets/audio/sfx/knight_death.ogg"),
	"shaman_hurt": [preload("res://assets/audio/sfx/shaman_hurt_0.ogg"), preload("res://assets/audio/sfx/shaman_hurt_1.ogg")],
	"shaman_death": preload("res://assets/audio/sfx/shaman_death.ogg"),
	"champion_hurt": [preload("res://assets/audio/sfx/champion_hurt_0.ogg"), preload("res://assets/audio/sfx/champion_hurt_1.ogg")],
	"champion_death": preload("res://assets/audio/sfx/champion_death.ogg"),
	"champion_roar": preload("res://assets/audio/sfx/champion_roar.ogg"),
	"enrage": preload("res://assets/audio/sfx/enrage.ogg"),
	# Dungeon
	"summon": preload("res://assets/audio/sfx/summon.ogg"),
	"spike_warn": preload("res://assets/audio/sfx/spike_warn.ogg"),
	"spike_up": preload("res://assets/audio/sfx/spike_up.ogg"),
	"break_wood": [preload("res://assets/audio/sfx/break_wood_0.ogg"), preload("res://assets/audio/sfx/break_wood_1.ogg")],
	"break_pot": [preload("res://assets/audio/sfx/break_pot_0.ogg"), preload("res://assets/audio/sfx/break_pot_1.ogg")],
	"chest_open": preload("res://assets/audio/sfx/chest_open.ogg"),
	"door_open": preload("res://assets/audio/sfx/door_open.ogg"),
	"key_pickup": preload("res://assets/audio/sfx/key_pickup.ogg"),
	"bone_pickup": [preload("res://assets/audio/sfx/bone_pickup_0.ogg"), preload("res://assets/audio/sfx/bone_pickup_1.ogg"), preload("res://assets/audio/sfx/bone_pickup_2.ogg")],
	"heart": preload("res://assets/audio/sfx/heart.ogg"),
	"heal": preload("res://assets/audio/sfx/heal.ogg"),
	"timer_tick": preload("res://assets/audio/sfx/timer_tick.ogg"),
	# Menus and endings
	"ui_hover": preload("res://assets/audio/sfx/ui_hover.ogg"),
	"ui_click": preload("res://assets/audio/sfx/ui_click.ogg"),
	"card_flip": preload("res://assets/audio/sfx/card_flip.ogg"),
	"upgrade_pick": preload("res://assets/audio/sfx/upgrade_pick.ogg"),
	"buy": preload("res://assets/audio/sfx/buy.ogg"),
	"equip": preload("res://assets/audio/sfx/equip.ogg"),
	"victory": preload("res://assets/audio/sfx/victory.ogg"),
	"defeat": preload("res://assets/audio/sfx/defeat.ogg"),
}

var _last_played: Dictionary = {}  # name -> ms


func _ready() -> void:
	# Keep sounds working in paused screens (pause menu, upgrade picker).
	process_mode = Node.PROCESS_MODE_ALWAYS


func play(sound_name: String, world_pos: Vector2 = Vector2.INF, jitter: bool = true) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound_name, -MIN_GAP_MS)) < MIN_GAP_MS:
		return
	_last_played[sound_name] = now
	var entry = LIBRARY.get(sound_name)
	var stream: AudioStream = entry.pick_random() if entry is Array else entry
	if stream == null:
		push_warning("Sfx: unknown sound '%s'" % sound_name)
		return
	play_stream(stream, world_pos, jitter)


func play_stream(stream: AudioStream, world_pos: Vector2 = Vector2.INF, jitter: bool = true) -> void:
	if stream == null:
		return
	var pitch := randf_range(1.0 - PITCH_JITTER, 1.0 + PITCH_JITTER) if jitter else 1.0

	if world_pos == Vector2.INF:
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = BUS
		p.pitch_scale = pitch
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
		return

	var p2d := AudioStreamPlayer2D.new()
	p2d.stream = stream
	p2d.bus = BUS
	p2d.pitch_scale = pitch
	add_child(p2d)
	p2d.global_position = world_pos
	p2d.finished.connect(p2d.queue_free)
	p2d.play()


func stop_all(fade: float = 0.5) -> void:
	for p in get_children():
		var t := p.create_tween()
		t.tween_property(p, "volume_db", -40.0, fade)
		t.tween_callback(p.queue_free)
