extends Node

# State of the current run: seed, picked upgrades and the stat modifiers they
# add up to. Reset by start_run() at the beginning of every new game.
# Gameplay code reads modifiers through the helpers at the bottom, so base
# stats in scenes stay the reference and upgrades only scale them.

signal upgrades_changed()

# Run layout: each floor is ROOMS_PER_FLOOR generated rooms, then the floor's
# hand-made finale level. Clearing the floor 3 finale wins the run.
const ROOMS_PER_FLOOR: int = 4
const FLOOR_COUNT: int = 3
const GENERATED_ROOM_SCENE: String = "res://scenes/levels/generated_room.tscn"
const FLOOR_FINALES: Array[String] = [
	"res://scenes/levels/level_1_map.tscn",
	"res://scenes/levels/level_2_map.tscn",
	"res://scenes/levels/level_3_map.tscn",
]
const FINALE_NAMES: Array[String] = ["The Cells", "The Deep Halls", "The Final Chamber"]

# What a generated room can be. The player picks between two kinds at the exits
# of the first rooms of a floor. "champion" and "finale" are fixed, not picked.
const ROOM_KINDS: Dictionary = {
	"fight": {"title": "Fight", "hint": "Upgrade", "color": Color(0.8, 0.9, 1.0)},
	"elite": {"title": "Elite", "hint": "Hard - rare upgrade", "color": Color(1.0, 0.45, 0.1)},
	"survival": {"title": "Survive", "hint": "Upgrade + bones", "color": Color(1.0, 0.35, 0.3)},
	"treasure": {"title": "Treasure", "hint": "Bones, no upgrade", "color": Color(1.0, 0.9, 0.35)},
	"rest": {"title": "Rest", "hint": "Heal, no upgrade", "color": Color(0.4, 1.0, 0.65)},
	"champion": {"title": "Champion", "hint": "Rare upgrade", "color": Color(1.0, 0.4, 0.25)},
	"finale": {"title": "Finale", "hint": "", "color": Color(0.85, 0.6, 1.0)},
}
const COMBAT_DOOR_WEIGHTS: Dictionary = {"fight": 0.4, "elite": 0.3, "survival": 0.3}
const OTHER_DOOR_WEIGHTS: Dictionary = {"treasure": 0.35, "rest": 0.35, "elite": 0.15, "survival": 0.15}

const CHOICES_PER_PICK: int = 3
const REROLLS_PER_PICK: int = 1
const RARITY_WEIGHTS: Array[float] = [70.0, 25.0, 5.0]

# Additive modifiers. *_mult values start at 1.0 and are multiplied into stats.
const DEFAULT_MODS: Dictionary = {
	"damage_mult": 1.0,
	"attack_speed_mult": 1.0,
	"move_speed_mult": 1.0,
	"dash_cooldown_mult": 1.0,
	"crit_chance": 0.0,
	"finisher_mult_bonus": 0.0,
	"heal_on_kill": 0,
	"heart_drop_bonus": 0.0,
	"perfect_window_bonus": 0.0,
	"empower_mult_bonus": 0.0,
	"finisher_area_mult": 1.0,
	"lifesteal": 0.0,      # fraction of damage dealt healed back
	"dash_damage": 0.0,    # damage dealt to enemies the dash passes through
}

const WIN_BONE_BONUS: int = 50
const THICK_HIDE_HP: int = 25

var run_seed: int = 0
var rng := RandomNumberGenerator.new()
var picked: Array[String] = []
var mods: Dictionary = DEFAULT_MODS.duplicate()
var floor_index: int = 1
var bonus_pick: bool = false
var bones_this_run: int = 0
var bones_mult: float = 1.0
var rerolls_per_pick: int = REROLLS_PER_PICK
var last_run_bones: int = 0  # banked amount shown on the end screens
var _bones_banked: bool = false
signal bones_changed(total: int)  # next upgrade pick offers rare+ only (mini-boss reward)
var room_kind: String = "fight"  # see ROOM_KINDS
var next_kind: String = "fight"  # set by the door the player walks through
var room_index: int = 1  # 1..ROOMS_PER_FLOOR = generated rooms, ROOMS_PER_FLOOR + 1 = finale


func start_run(p_seed: int = -1) -> void:
	if p_seed < 0:
		var r := RandomNumberGenerator.new()
		r.randomize()
		p_seed = r.randi() % 1000000
	run_seed = p_seed
	rng.seed = run_seed
	seed(run_seed)  # global randf() (heart drops etc.) follows the run seed too
	picked.clear()
	mods = DEFAULT_MODS.duplicate()
	floor_index = 1
	room_index = 1
	room_kind = "fight"
	next_kind = "fight"
	bonus_pick = false
	bones_this_run = 0
	_bones_banked = false
	_apply_unlocks()
	_apply_debug_start()
	upgrades_changed.emit()


func _apply_unlocks() -> void:
	# Permanent Camp unlocks (UnlockCatalog), applied at the start of a run.
	bones_mult = 1.25 if SaveData.is_unlocked("bone_collector") else 1.0
	rerolls_per_pick = REROLLS_PER_PICK + (1 if SaveData.is_unlocked("lucky_coin") else 0)
	var pd: Node = get_node_or_null("/root/PlayerData")
	if pd:
		for tier in ["thick_hide_1", "thick_hide_2", "thick_hide_3"]:
			if SaveData.is_unlocked(tier):
				pd.increase_max_hp(THICK_HIDE_HP)
	if SaveData.is_unlocked("head_start"):
		var commons: Array[UpgradeData] = []
		for u in UpgradeCatalog.all():
			if u.rarity == UpgradeData.Rarity.COMMON and is_available(u):
				commons.append(u)
		if not commons.is_empty():
			apply(commons[rng.randi_range(0, commons.size() - 1)])


func add_bones(amount: int) -> int:
	var added := int(round(amount * bones_mult))
	bones_this_run += added
	bones_changed.emit(bones_this_run)
	return added


# Moves this run's bones into the save (once per run). Called when the run
# ends any way: death, victory, or quitting/restarting from the pause menu.
func bank_bones(won: bool) -> int:
	if _bones_banked:
		return last_run_bones
	_bones_banked = true
	last_run_bones = bones_this_run + (WIN_BONE_BONUS if won else 0)
	SaveData.add_bones(last_run_bones)
	return last_run_bones


func _notification(what: int) -> void:
	# Closing the window mid-run still keeps the bones collected so far.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and bones_this_run > 0:
		bank_bones(false)


func _apply_debug_start() -> void:
	# Playtesting shortcut, debug builds only: run the game with
	#   godot --path . -- --start-room=2.3
	# and every new game starts at floor 2, room 3. Rooms 1-4 only: the run
	# always opens in a generated room, so finales are reached by playing.
	if not OS.is_debug_build():
		return
	for arg in OS.get_cmdline_user_args():
		# --room-kind=treasure (or elite, survival, rest) for the first room.
		if arg.begins_with("--room-kind="):
			var kind := arg.trim_prefix("--room-kind=")
			if COMBAT_DOOR_WEIGHTS.has(kind) or OTHER_DOOR_WEIGHTS.has(kind):
				room_kind = kind
		if not arg.begins_with("--start-room="):
			continue
		var parts := arg.trim_prefix("--start-room=").split(".")
		if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
			floor_index = clampi(parts[0].to_int(), 1, FLOOR_COUNT)
			room_index = clampi(parts[1].to_int(), 1, ROOMS_PER_FLOOR)
	if room_index == ROOMS_PER_FLOOR:
		room_kind = "champion"


# --- Room progression --------------------------------------------------------

func is_finale() -> bool:
	return room_index > ROOMS_PER_FLOOR


func current_scene_path() -> String:
	if is_finale():
		return FLOOR_FINALES[clampi(floor_index - 1, 0, FLOOR_FINALES.size() - 1)]
	return GENERATED_ROOM_SCENE


# Moves to the next room and returns its scene path. Returns "" past the end.
func advance_room() -> String:
	room_index += 1
	if room_index > ROOMS_PER_FLOOR + 1:
		floor_index += 1
		room_index = 1
	if is_finale():
		room_kind = "finale"
	elif room_index == ROOMS_PER_FLOOR:
		room_kind = "champion"
	else:
		room_kind = next_kind if room_index > 1 else "fight"
	next_kind = "fight"
	if floor_index > FLOOR_COUNT:
		return ""
	return current_scene_path()


# The room kinds behind the current room's exits, left to right.
func door_options() -> Array[String]:
	if room_index >= ROOMS_PER_FLOOR:
		return ["finale"]
	if room_index == ROOMS_PER_FLOOR - 1:
		return ["champion"]
	# One combat door, one other. Seeded, so a run seed offers the same doors.
	# Special rooms never come twice in a row.
	var r := RandomNumberGenerator.new()
	r.seed = hash("doors:%d:%d:%d" % [run_seed, floor_index, room_index])
	var skip: Array[String] = []
	if room_kind != "fight":
		skip.append(room_kind)
	var first := _roll_kind(r, COMBAT_DOOR_WEIGHTS, skip)
	skip.append(first)
	var second := _roll_kind(r, OTHER_DOOR_WEIGHTS, skip)
	if r.randf() < 0.5:
		return [first, second]
	return [second, first]


func _roll_kind(r: RandomNumberGenerator, weights: Dictionary, skip: Array[String]) -> String:
	var total := 0.0
	for kind in weights:
		if kind not in skip:
			total += weights[kind]
	var roll := r.randf() * total
	var last := "fight"
	for kind in weights:
		if kind in skip:
			continue
		last = kind
		roll -= weights[kind]
		if roll <= 0.0:
			break
	return last


func is_new_floor() -> bool:
	return room_index == 1


func room_seed() -> int:
	# Stable per run + room, independent of combat randomness.
	return hash("%d:%d:%d:%s" % [run_seed, floor_index, room_index, room_kind])


func room_label() -> String:
	if is_finale():
		return "Floor %d — %s" % [floor_index, FINALE_NAMES[clampi(floor_index - 1, 0, FINALE_NAMES.size() - 1)]]
	if room_index == ROOMS_PER_FLOOR:
		return "Floor %d · Champion" % floor_index
	var label := "Floor %d · Room %d/%d" % [floor_index, room_index, ROOMS_PER_FLOOR]
	if room_kind != "fight":
		label += " · " + str(ROOM_KINDS[room_kind].title)
	return label


func stacks_of(id: String) -> int:
	return picked.count(id)


func is_available(u: UpgradeData) -> bool:
	if stacks_of(u.id) >= u.max_stacks:
		return false
	if u.unlock_id != "" and not SaveData.is_unlocked(u.unlock_id):
		return false
	if u.effects.has("restore_life"):
		var pd: Node = get_node_or_null("/root/PlayerData")
		if pd and pd.lives >= pd.MAX_LIVES:
			return false
	return true


func roll_choices(count: int = CHOICES_PER_PICK, exclude: Array[String] = [], min_rarity: int = UpgradeData.Rarity.COMMON) -> Array[UpgradeData]:
	var pool: Array[UpgradeData] = []
	for u in UpgradeCatalog.all():
		if is_available(u) and u.id not in exclude and u.rarity >= min_rarity:
			pool.append(u)
	var result: Array[UpgradeData] = []
	while result.size() < count and not pool.is_empty():
		var total := 0.0
		for u in pool:
			total += RARITY_WEIGHTS[u.rarity]
		var roll := rng.randf() * total
		for u in pool:
			roll -= RARITY_WEIGHTS[u.rarity]
			if roll <= 0.0:
				result.append(u)
				pool.erase(u)
				break
	return result


func apply(u: UpgradeData) -> void:
	picked.append(u.id)
	var pd: Node = get_node_or_null("/root/PlayerData")
	for key in u.effects:
		var amount = u.effects[key]
		match key:
			"max_hp":
				if pd:
					pd.increase_max_hp(int(amount))
			"restore_life":
				if pd:
					pd.restore_life()
			"max_hp_loss":
				if pd:
					pd.increase_max_hp(-mini(int(amount), pd.max_hp - 60))
			_:
				if mods.has(key):
					mods[key] += amount
				else:
					push_warning("RunState: unknown upgrade effect '%s'" % key)
	upgrades_changed.emit()


func picked_titles() -> Array[String]:
	# "Sharpened Blade x2", in pick order, one entry per upgrade.
	var out: Array[String] = []
	var seen: Array[String] = []
	for id in picked:
		if id in seen:
			continue
		seen.append(id)
		var u := UpgradeCatalog.by_id(id)
		var n := stacks_of(id)
		out.append(u.title + (" x%d" % n if n > 1 else ""))
	return out


# --- Read helpers used by gameplay code -------------------------------------

func mod(key: String) -> float:
	return float(mods.get(key, DEFAULT_MODS.get(key, 0.0)))


func roll_crit() -> bool:
	# Global randf so combat rolls never shift which upgrades the run seed offers.
	return randf() < mod("crit_chance")
