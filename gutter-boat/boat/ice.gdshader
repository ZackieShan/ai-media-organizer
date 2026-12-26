shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back;

// An ice cube: clear at the edges, cloudy in the middle, wet and shining.

uniform vec3 color : source_color = vec3(0.8, 0.92, 0.98);
// Not used by ice, but every part's material has them.
uniform float soak = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tint_amount = 0.0;
uniform vec3 half_size = vec3(0.012);

varying vec3 own;

float hash3(vec3 cell) {
	return fract(sin(dot(cell, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 at) {
	vec3 cell = floor(at);
	vec3 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash3(cell), hash3(cell + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(cell + vec3(0.0, 1.0, 0.0)), hash3(cell + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(cell + vec3(0.0, 0.0, 1.0)), hash3(cell + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(cell + vec3(0.0, 1.0, 1.0)), hash3(cell + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z
	);
}

void vertex() {
	own = VERTEX;
}

void fragment() {
	// Cloudy with trapped air toward the middle of each face.
	vec3 share = abs(own) / max(half_size, vec3(0.0001));
	float edge = max(max(min(share.x, share.y), min(share.y, share.z)), min(share.x, share.z));
	float cloud = (1.0 - smoothstep(0.35, 0.95, edge)) * (0.55 + 0.45 * noise3(own * 500.0));
	float bubbles = smoothstep(0.78, 0.9, noise3(own * 1600.0)) * 0.5;
	float facing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 shade = mix(color, vec3(0.97, 0.98, 1.0), clamp(cloud + bubbles, 0.0, 1.0));
	ALBEDO = mix(shade, tint, tint_amount);
	ALPHA = clamp(0.4 + cloud * 0.5 + bubbles * 0.3 + facing * 0.35, 0.0, 0.96);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	RIM = 0.4;
	RIM_TINT = 0.2;
}
