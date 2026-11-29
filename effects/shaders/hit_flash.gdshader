shader_type canvas_item;

// Character shader: optional palette swap + hit flash.
//
// Palette swap: pixels whose hue is within hue_width of source_hue (and are
// saturated enough to be "team colour", not skin/metal) get target_hue, with
// saturation and value scaled. Used for player skins and enemy variants
// (Shield Knight, Goblin Shaman) without new sprite art.
//
// Hit flash: COLOR already includes the texture and modulate/self_modulate,
// so tints like the enrage red still apply when flash is 0, and flash = 1
// turns the sprite solid flash_color.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

uniform bool swap_enabled = false;
uniform float source_hue : hint_range(0.0, 1.0) = 0.55;
uniform float hue_width : hint_range(0.0, 0.5) = 0.12;
uniform float target_hue : hint_range(0.0, 1.0) = 0.0;
uniform float sat_mult = 1.0;
uniform float val_mult = 1.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	if (swap_enabled) {
		vec3 hsv = rgb2hsv(COLOR.rgb);
		float dh = abs(hsv.x - source_hue);
		dh = min(dh, 1.0 - dh);  // hue wraps around
		if (dh < hue_width && hsv.y > 0.25) {
			hsv.x = target_hue;
			hsv.y = clamp(hsv.y * sat_mult, 0.0, 1.0);
			hsv.z = clamp(hsv.z * val_mult, 0.0, 1.0);
			COLOR.rgb = hsv2rgb(hsv);
		}
	}
	COLOR.rgb = mix(COLOR.rgb, flash_color.rgb, flash);
}
