shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, shadows_disabled, ambient_light_disabled;
// Water pouring off an edge in a sheet: streaks that run down it, breaking
// up into drops lower down.

uniform vec3 color : source_color = vec3(0.82, 0.88, 0.9);
/// How much is pouring, from 0 (drips) to 1 (a solid sheet).
uniform float amount = 0.6;
uniform float speed = 1.6;
global uniform float rain;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// UV.x across the sheet, UV.y from the lip (0) to the foot (1). It falls faster the further it has fallen.
	float fallen = sqrt(UV.y);
	float pour = clamp(amount * (0.45 + 0.9 * rain), 0.05, 1.0);
	float streaks = noise(vec2(UV.x * 46.0, fallen * 3.0 - TIME * speed));
	float fine = noise(vec2(UV.x * 150.0, fallen * 9.0 - TIME * speed * 2.2));
	float sheet = smoothstep(1.0 - pour, 1.0 - pour + 0.35, streaks * 0.7 + fine * 0.3 + (1.0 - UV.y) * 0.25);
	// It breaks into drops toward the foot.
	sheet *= mix(1.0, smoothstep(0.35, 0.7, noise(vec2(UV.x * 60.0, fallen * 22.0 - TIME * speed * 5.0))), UV.y);
	// Ragged at both ends of the lip.
	sheet *= smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x);
	ALBEDO = color;
	ALPHA = sheet * 0.75;
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	EMISSION = color * 0.12;
}
