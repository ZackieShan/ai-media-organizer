shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, ambient_light_disabled;
// The water standing in the bottom of a catch basin: dark, with foam where
// the fall lands in it, drifting to the pipe that carries it away.

uniform vec3 color : source_color = vec3(0.07, 0.09, 0.08);
uniform vec3 foam_color : source_color = vec3(0.75, 0.8, 0.78);
/// Which way it drifts, in its own space, and how fast.
uniform vec2 drift = vec2(0.0, -0.25);
/// Where the fall lands, in its own space, and how wide the foam spreads.
uniform vec2 landing = vec2(0.0);
uniform float landing_reach = 0.22;

varying vec2 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Slow swells, and rings running out from where the fall lands.
float surface(vec2 p) {
	vec2 moved = p - drift * TIME;
	float swells = noise(moved * 9.0) * 0.7 + noise(moved * 21.0 + 5.0) * 0.3;
	float out_from_fall = abs(p.x - landing.x);
	float rings = sin(out_from_fall * 95.0 - TIME * 9.0 + noise(p * vec2(4.0, 11.0)) * 5.0) * exp(-out_from_fall * 7.0);
	return swells + rings * 0.22;
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float e = 0.006;
	float here = surface(at);
	vec2 slope = vec2(surface(at + vec2(e, 0.0)) - here, surface(at + vec2(0.0, e)) - here) / e * 0.012;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x, 1.0, -slope.y)), 0.0)).xyz);
	// Foam: it boils up along the foot of the fall, then thins to a lace of bubbles that drifts off.
	float near_fall = 1.0 - smoothstep(0.0, landing_reach, abs(at.x - landing.x));
	float beat = TIME * 3.0;
	float boil = mix(noise(at * 46.0 + floor(beat) * 3.7), noise(at * 46.0 + (floor(beat) + 1.0) * 3.7), smoothstep(0.0, 1.0, fract(beat)));
	vec2 carried = at - drift * TIME * 1.2 - vec2(0.03 * TIME, 0.0);
	float patches = noise(carried * 13.0) * 0.6 + noise(carried * 34.0 + 2.0) * 0.4;
	float bubbles = noise(carried * 120.0) * 0.55 + noise(carried * 260.0 + 9.0) * 0.45;
	float dense = smoothstep(0.45, 1.05, near_fall * 0.95 + boil * 0.35 + bubbles * 0.2 - 0.12);
	float lace = smoothstep(0.52, 0.8, patches) * smoothstep(0.35, 0.7, bubbles) * (0.15 + 0.5 * near_fall);
	float foam = clamp(dense * (0.55 + 0.45 * bubbles) + lace, 0.0, 1.0);
	ALBEDO = mix(color, foam_color, foam);
	ALPHA = 0.95;
	ROUGHNESS = mix(0.14, 0.8, foam);
	SPECULAR = mix(0.4, 0.15, foam);
}
