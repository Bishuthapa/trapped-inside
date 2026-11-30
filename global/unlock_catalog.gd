class_name UnlockCatalog
extends RefCounted

# Permanent upgrades bought at the Camp with bones. Kept small on purpose:
# they make the next run a little easier or add variety, but skill still
# decides a run. Effects are applied by RunState.start_run().
#
# Fields: id, title, description, cost, requires (id that must be owned
# first, "" for none), category ("power" | "variety" | "skin").

static var _all: Array[Dictionary] = []


static func all() -> Array[Dictionary]:
	if _all.is_empty():
		_all = [
			{"id": "thick_hide_1", "title": "Thick Hide I", "description": "Start every run with +25 max HP.", "cost": 40, "requires": "", "category": "power"},
			{"id": "thick_hide_2", "title": "Thick Hide II", "description": "Another +25 max HP (50 total).", "cost": 90, "requires": "thick_hide_1", "category": "power"},
			{"id": "thick_hide_3", "title": "Thick Hide III", "description": "Another +25 max HP (75 total).", "cost": 160, "requires": "thick_hide_2", "category": "power"},
			{"id": "lucky_coin", "title": "Lucky Coin", "description": "+1 reroll on every upgrade pick.", "cost": 120, "requires": "", "category": "power"},
			{"id": "head_start", "title": "Head Start", "description": "Begin each run with a random common upgrade.", "cost": 90, "requires": "", "category": "power"},
			{"id": "bone_collector", "title": "Bone Collector", "description": "Collect 25% more bones.", "cost": 100, "requires": "", "category": "power"},
			{"id": "arsenal", "title": "Forbidden Arsenal", "description": "Adds Vampiric Edge, Glass Cannon and Thunder Dash to the upgrade pool.", "cost": 150, "requires": "", "category": "variety"},
			# Skins: cosmetic only. "skin" = palette for the blue team colour.
			{"id": "skin_crimson", "title": "Crimson Knight", "description": "A knight in blood-red colours.", "cost": 60, "requires": "", "category": "skin", "skin": {"hue": 0.99, "sat": 1.0, "val": 0.95}},
			{"id": "skin_emerald", "title": "Emerald Knight", "description": "Forest-green colours.", "cost": 60, "requires": "", "category": "skin", "skin": {"hue": 0.36, "sat": 1.0, "val": 0.9}},
			{"id": "skin_gold", "title": "Gold Knight", "description": "Gleaming gold. Show off.", "cost": 120, "requires": "", "category": "skin", "skin": {"hue": 0.12, "sat": 1.0, "val": 1.15}},
			{"id": "skin_shadow", "title": "Shadow Knight", "description": "Black steel. Earned in the dark.", "cost": 160, "requires": "", "category": "skin", "skin": {"hue": 0.72, "sat": 0.25, "val": 0.45}},
		]
	return _all


static func _save() -> Node:
	# Static functions can't rely on the autoload identifier being resolved,
	# so look the SaveData singleton up through the scene tree.
	return (Engine.get_main_loop() as SceneTree).root.get_node("/root/SaveData")


static func by_id(id: String) -> Dictionary:
	for u in all():
		if u.id == id:
			return u
	return {}


static func can_buy(id: String) -> bool:
	var u := by_id(id)
	if u.is_empty() or _save().is_unlocked(id):
		return false
	if u.requires != "" and not _save().is_unlocked(u.requires):
		return false
	return _save().get_bones() >= int(u.cost)


static func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	_save().add_bones(-int(by_id(id).cost))
	_save().unlock(id)
	return true
