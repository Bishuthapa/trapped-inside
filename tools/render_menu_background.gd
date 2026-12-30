extends SceneTree

# Renders UI/menu_dungeon.png (the main menu background) from a generated room.
# Needs a window, so run it without --headless:
#   godot --path . --resolution 1800x900 --script res://tools/render_menu_background.gd

const OUT: String = "res://UI/menu_dungeon.png"
const ROOM_SEED: int = 77


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# load() at runtime: naming the classes here would compile them before the
	# autoloads they use exist.
	var builder = load("res://scripts/levels/room_builder.gd")
	var visuals = load("res://global/visuals.gd")
	var holder := Node2D.new()
	root.add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = ROOM_SEED
	var layout: Dictionary = builder.build(holder, rng, 1)
	var dark := CanvasModulate.new()
	dark.color = Color(0.5, 0.48, 0.6)
	holder.add_child(dark)
	for cell in holder.get_node("candles").get_used_cells():
		if cell.y == -3:
			visuals.add_light(holder, Vector2(cell) * 16 + Vector2(8, 8), visuals.CANDLE_COLOR, 170, 0.8)
	var cam := Camera2D.new()
	holder.add_child(cam)
	cam.zoom = Vector2.ONE * 1.75
	cam.position = Vector2(layout.size.x * 8.0 + 25, 178)
	cam.make_current()
	await create_timer(1.2, true, false, true).timeout
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT))
	print("saved ", OUT)
	quit()
