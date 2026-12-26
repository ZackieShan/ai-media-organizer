shader_type spatial;
// Old asphalt with a hollow in it that holds a puddle: stones of all sizes
// in tar, hairline cracks, a wet dark band above the waterline, and rain
// rings where the wet ground lies flat.

#include "res://hall/puddle.gdshaderinc"

uniform vec3 tar_color : source_color = vec3(0.115, 0.118, 0.125);
uniform vec3 stone_color : source_color = vec3(0.42, 0.42, 0.4);
uniform vec3 silt_color : source_color = vec3(0.32, 0.27, 0.2);
global uniform float rain;

varying vec2 at;

vec2 cell_point(vec2 cell) {
	return vec2(puddle_hash(cell), puddle_hash(cell + 17.0));
}

// Distance to the nearest stone, and which one.
vec2 stones(vec2 p) {
	vec2 cell = floor(p);
	float best = 9.0;
	float which = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 other = cell + vec2(float(x), float(y));
			float d = length(other + cell_point(other) - p);
			if (d < best) {
				best = d;
				which = puddle_hash(other + 3.0);
			}
		}
	}
	return vec2(best, which);
}

void vertex() {
	at = VERTEX.xz;
	VERTEX.y = ground_height(at);
	float step_out = 0.01;
	float dx = ground_height(at + vec2(step_out, 0.0)) - ground_height(at - vec2(step_out, 0.0));
	float dz = ground_height(at + vec2(0.0, step_out)) - ground_height(at - vec2(0.0, step_out));
	NORMAL = normalize(vec3(-dx, 2.0 * step_out, -dz));
}

void fragment() {
	float height = ground_height(at);
	// Stones in tar, at two sizes.
	vec2 big = stones(at * 260.0);
	vec2 small = stones(at * 700.0 + 9.0);
	float stone = (1.0 - smoothstep(0.22, 0.42, big.x)) * step(0.35, big.y);
	stone = max(stone, (1.0 - smoothstep(0.2, 0.4, small.x)) * step(0.55, small.y) * 0.7);
	vec3 color = mix(tar_color, stone_color * (0.55 + big.y * 0.6), stone * 0.75);
	// Worn, paler patches and darker patched ones.
	float worn = puddle_noise(at * 1.7 + 4.0);
	color *= 0.82 + worn * 0.36;
	// Hairline cracks: the edges between big uneven cells.
	vec2 slab = stones(at * 3.1 + vec2(puddle_noise(at * 6.0), puddle_noise(at * 6.0 + 5.0)) * 0.35);
	vec2 slab_next = stones(at * 3.1 + 0.012 + vec2(puddle_noise(at * 6.0), puddle_noise(at * 6.0 + 5.0)) * 0.35);
	float crack = step(0.001, abs(slab.y - slab_next.y));
	color *= 1.0 - crack * 0.6;
	// Silt settles in the bottom of the hollow.
	float under = clamp((-water_below - height) / puddle_depth, 0.0, 1.0);
	color = mix(color, silt_color * (0.7 + 0.3 * puddle_noise(at * 40.0)), smoothstep(0.1, 0.9, under) * 0.75);
	// Wet and dark just above the water, where it laps.
	float above = height + water_below;
	float damp = 1.0 - smoothstep(0.0, 0.012, above);
	color *= mix(1.0, 0.6, damp);
	float flat_and_wet = 0.55 + 0.45 * damp;
	// Rain rings on the wet ground.
	float ring = 0.0;
	if (rain > 0.01) {
		for (int layer = 0; layer < 2; layer++) {
			vec2 grid = at * (9.0 + float(layer) * 5.0) + float(layer) * 13.7;
			vec2 cell = floor(grid);
			float seed = puddle_hash(cell + float(layer));
			float age = fract(TIME * (0.9 + seed * 0.6) + seed * 7.0);
			vec2 middle = cell + 0.25 + 0.5 * cell_point(cell + 2.0);
			float far = length(grid - middle);
			ring += (1.0 - smoothstep(0.0, 0.05, abs(far - age * 0.45))) * (1.0 - age) * step(seed, rain * 0.9);
		}
	}
	ALBEDO = color;
	ROUGHNESS = mix(0.5, 0.16, flat_and_wet) + stone * 0.12 - ring * 0.1;
	SPECULAR = 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	// The stones stand a little proud of the tar.
	float bump = stone * 0.6 + ring;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(dFdx(bump), 0.0, dFdy(bump), 0.0)).xyz * -18.0);
}
