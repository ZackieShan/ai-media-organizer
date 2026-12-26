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

float surface(vec2 p) {
	vec2 moved = p - drift * TIME;
	return noise(moved * 14.0) * 0.6 + noise(moved * 37.0 + 5.0) * 0.4;
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float e = 0.01;
	float here = surface(at);
	vec2 slope = vec2(surface(at + vec2(e, 0.0)) - here, surface(at + vec2(0.0, e)) - here) / e * 0.03;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x, 1.0, -slope.y)), 0.0)).xyz);
	// Foam under the fall, torn into streaks as it drifts off.
	float near_fall = 1.0 - smoothstep(0.0, landing_reach, abs(at.x - landing.x) * 0.6 + abs(at.y - landing.y) * 0.25);
	float churn = noise((at - drift * TIME * 1.5) * 30.0);
	float streaky = noise(vec2(at.x * 40.0, (at.y - drift.y * TIME * 1.5) * 9.0));
	float foam = smoothstep(0.55, 0.9, near_fall * 0.8 + churn * 0.3 + streaky * 0.3 - 0.25) * near_fall;
	ALBEDO = mix(color, foam_color, foam);
	ALPHA = 0.93;
	ROUGHNESS = mix(0.06, 0.6, foam);
	SPECULAR = 0.7;
}
