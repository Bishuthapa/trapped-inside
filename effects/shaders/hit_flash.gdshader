shader_type canvas_item;

// White (or tinted) hit flash. COLOR already includes the texture and the
// node's modulate/self_modulate, so tints like the enrage red still apply
// when flash is 0, and flash = 1 turns the sprite solid flash_color.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash);
}
