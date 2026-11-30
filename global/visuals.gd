class_name Visuals
extends RefCounted

# Shared visual helpers: lights, blob shadows, hit-flash materials.
# Static so any script can call Visuals.add_light(...) without an autoload.

const HIT_FLASH_SHADER: Shader = preload("res://effects/shaders/hit_flash.gdshader")

# Darkness of the world; lights brighten it back up. Kept fairly bright so
# readability never depends on standing near a light.
const AMBIENT: Color = Color(0.7, 0.68, 0.78)
const CANDLE_COLOR: Color = Color(1.0, 0.72, 0.42)

static var _light_texture: GradientTexture2D


static func light_texture() -> GradientTexture2D:
	if _light_texture == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_light_texture = GradientTexture2D.new()
		_light_texture.gradient = g
		_light_texture.fill = GradientTexture2D.FILL_RADIAL
		_light_texture.fill_from = Vector2(0.5, 0.5)
		_light_texture.fill_to = Vector2(1.0, 0.5)
		_light_texture.width = 256
		_light_texture.height = 256
	return _light_texture


static func add_light(parent: Node, local_pos: Vector2, color: Color, radius: float, energy: float, flicker: bool = false) -> PointLight2D:
	var light := PointLight2D.new()
	light.texture = light_texture()
	light.texture_scale = radius / 128.0
	light.color = color
	light.energy = energy
	light.position = local_pos
	if flicker:
		light.set_script(preload("res://effects/flicker_light.gd"))
	parent.add_child(light)
	return light


static func add_shadow(body: Node2D, width: float = 44.0, height: float = 14.0, y: float = 0.0) -> Node2D:
	var shadow := Node2D.new()
	shadow.name = "BlobShadow"
	shadow.set_script(preload("res://effects/blob_shadow.gd"))
	shadow.set("size", Vector2(width, height))
	shadow.position = Vector2(0, y)
	body.add_child(shadow)
	body.move_child(shadow, 0)  # under the sprite
	return shadow


static func give_flash_material(item: CanvasItem) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = HIT_FLASH_SHADER
	item.material = mat
	return mat


static func set_palette(item: CanvasItem, source_hue: float, target_hue: float, sat_mult: float = 1.0, val_mult: float = 1.0, hue_width: float = 0.12) -> void:
	# Recolour the sprite's team colour (see hit_flash.gdshader).
	var mat := item.material as ShaderMaterial
	if mat == null:
		mat = give_flash_material(item)
	mat.set_shader_parameter("swap_enabled", true)
	mat.set_shader_parameter("source_hue", source_hue)
	mat.set_shader_parameter("target_hue", target_hue)
	mat.set_shader_parameter("sat_mult", sat_mult)
	mat.set_shader_parameter("val_mult", val_mult)
	mat.set_shader_parameter("hue_width", hue_width)


static func clear_palette(item: CanvasItem) -> void:
	var mat := item.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("swap_enabled", false)


static func flash(item: CanvasItem, color: Color = Color.WHITE, duration: float = 0.14) -> void:
	var mat := item.material as ShaderMaterial
	if mat == null or mat.shader != HIT_FLASH_SHADER:
		return
	mat.set_shader_parameter("flash_color", color)
	mat.set_shader_parameter("flash", 1.0)
	var tween := item.create_tween()
	tween.tween_method(func(v: float) -> void: mat.set_shader_parameter("flash", v), 1.0, 0.0, duration).set_ease(Tween.EASE_IN)
