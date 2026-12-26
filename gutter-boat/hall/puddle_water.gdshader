shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Rainwater standing in a hollow: clear at the edge, tea-coloured where it
// is deep, mirroring the sky, with slow ripples and the rings of the rain.

#include "res://hall/puddle.gdshaderinc"

uniform sampler2D screen_behind : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 deep_color : source_color = vec3(0.16, 0.15, 0.11);
uniform float murk = 34.0;
uniform float bending = 0.03;
global uniform float rain;

/// Where the boats are (x, z) and how big (w), so the water can ring round them.
uniform vec4 boats[12];
uniform int boat_count = 0;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

float rings(vec2 p, float time) {
	float total = 0.0;
	for (int layer = 0; layer < 3; layer++) {
		vec2 grid = p * (7.0 + float(layer) * 4.0) + float(layer) * 21.3;
		vec2 cell = floor(grid);
		float seed = puddle_hash(cell + float(layer) * 3.0);
		float age = fract(time * (0.7 + seed * 0.5) + seed * 9.0);
		vec2 middle = cell + 0.2 + 0.6 * vec2(puddle_hash(cell + 5.0), puddle_hash(cell + 11.0));
		float far = length(grid - middle);
		float wave = sin((far - age * 0.5) * 60.0) * (1.0 - smoothstep(0.0, 0.07, abs(far - age * 0.5)));
		total += wave * (1.0 - age) * (1.0 - age) * step(seed, rain);
	}
	return total;
}

float surface(vec2 p) {
	float high = sin(p.x * 23.0 + TIME * 1.3) * 0.25 + sin(p.y * 31.0 - TIME * 1.7) * 0.2 + sin((p.x + p.y) * 47.0 + TIME * 2.3) * 0.12;
	high += rings(p, TIME) * 1.6;
	// Each boat sends out slow rings as it bobs.
	for (int index = 0; index < boat_count; index++) {
		float far = length(p - boats[index].xy);
		float reach = boats[index].z * 4.0;
		high += sin(far * 150.0 - TIME * 5.0 + boats[index].w) * 0.16 * (1.0 - smoothstep(boats[index].z * 0.4, reach, far));
	}
	return high;
}

void fragment() {
	float depth = -water_below - ground_height(at);
	if (depth <= 0.0) {
		discard;
	}
	float e = 0.004;
	float here = surface(at);
	vec2 slope = vec2(surface(at + vec2(e, 0.0)) - here, surface(at + vec2(0.0, e)) - here) / e * 0.0016;
	vec3 tilted = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(tilted, 0.0)).xyz);
	// What lies under it, bent a little, and stained by how much water it is seen through.
	vec2 bent = SCREEN_UV + slope * bending * clamp(depth * 40.0, 0.0, 1.0);
	vec3 bed = textureLod(screen_behind, bent, 0.0).rgb;
	float through = 1.0 - exp(-murk * depth);
	ALBEDO = mix(bed, deep_color, through);
	// Thin water at the very edge fades into the wet ground.
	ALPHA = smoothstep(0.0, 0.0025, depth);
	ROUGHNESS = 0.04;
	SPECULAR = 0.7;
	METALLIC = 0.0;
}
