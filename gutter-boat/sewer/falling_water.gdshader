shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, shadows_disabled, ambient_light_disabled;
// Water pouring off an edge in a sheet. It leaves the lip whole and clear,
// so you see the bricks through it, bent. As it falls it gets quicker and
// so thinner, and pulls apart into strands, white where they fill with air.

uniform vec3 color : source_color = vec3(0.82, 0.88, 0.9);
/// How much is pouring, from 0 (drips) to 1 (a solid sheet).
uniform float amount = 0.6;
uniform float speed = 1.6;
uniform sampler2D screen_behind : hint_screen_texture, repeat_disable, filter_linear;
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

// How thick the water is here, from 0 to 1: threads within threads, each
// far longer than it is wide, all running down.
float threads(float across, float fallen) {
	// They wander a little sideways on the way.
	across += (noise(vec2(across * 9.0, fallen * 1.6 - TIME * speed * 0.35)) - 0.5) * 0.035 * fallen;
	return noise(vec2(across * 34.0, fallen * 0.9 - TIME * speed * 0.5)) * 0.42
			+ noise(vec2(across * 95.0 + 7.0, fallen * 1.8 - TIME * speed * 1.0)) * 0.33
			+ noise(vec2(across * 240.0 + 3.0, fallen * 4.5 - TIME * speed * 2.4)) * 0.25;
}

void fragment() {
	// UV.x across the sheet, UV.y from the lip (0) to the foot (1). Time taken to fall goes as the root of how far.
	float fallen = sqrt(UV.y);
	float pour = clamp(amount * (0.5 + 0.8 * rain), 0.05, 1.0);
	float here = threads(UV.x, fallen);
	float beside = threads(UV.x + 0.004, fallen);
	// The gaps open as it goes down, sooner if there is less of it.
	float gap = mix(-0.25, mix(0.62, 0.34, pour), smoothstep(0.02, 0.9, UV.y));
	float cover = smoothstep(gap, gap + 0.2, here);
	vec3 side = normalize(dFdx(VERTEX) * dFdx(UV.x) + dFdy(VERTEX) * dFdy(UV.x) + vec3(1e-5));
	NORMAL = normalize(NORMAL - side * clamp((beside - here) * 7.0, -0.9, 0.9));
	vec3 behind = textureLod(screen_behind, SCREEN_UV + NORMAL.xy * 0.014 + vec2((beside - here) * 0.1, 0.0), 0.0).rgb;
	// Air gets into the fast thin strands and at the foot, where it breaks.
	float white = smoothstep(0.5, 0.85, here + UV.y * 0.3 - 0.06) * mix(0.12, 0.6, UV.y);
	// The brow of the fall, where it turns over the lip, catches the light.
	white += 0.18 * (1.0 - smoothstep(0.0, 0.06, UV.y));
	ALBEDO = color * white * 0.7;
	EMISSION = behind * mix(vec3(0.93, 0.96, 0.95), vec3(0.66, 0.74, 0.73), here) * (1.0 - white);
	ALPHA = cover * smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x) * smoothstep(1.0, 0.94, UV.y);
	ROUGHNESS = mix(0.16, 0.7, white);
	SPECULAR = 0.35;
}
