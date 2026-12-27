shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// The water surface, drawn from the simulation.
//
// The mesh is a sheet with one corner over the middle of every cell of the
// water grid. Each corner carries UV = (cell along the street, cell across
// it) and TANGENT = the downstream direction. The vertex stage looks up how
// deep the water is in that cell and lifts the corner to the real surface.
// Dry corners are tucked level with the water next to them, so the sheet
// runs into the ground and the ground hides it: that line is the shore.
// The fragment stage shows the street through the water, bent by the
// ripples and dimmed and stained by however much water is in the way, lays
// small ripples on it that ride the real current, rings it where the rain
// lands, and whitens it where the simulation says the water is breaking.
// The sky is mirrored in it by the engine's own lighting.
//
// It reads the screen behind it, so it is drawn after everything solid.

// depth, depth * speed along, depth * speed across, foam
uniform sampler2D water_map : filter_nearest, repeat_disable;
// bed height in red
uniform sampler2D bed_map : filter_nearest, repeat_disable;
uniform vec2 cell_size = vec2(0.04, 0.025);
uniform float offset_min = -0.25;
uniform float flow_time = 0.0;

uniform sampler2D screen_behind : hint_screen_texture, repeat_disable, filter_linear;
// The colour of the water itself, where it is too deep to see through.
uniform vec3 deep_color : source_color = vec3(0.2, 0.21, 0.17);
// What a thin film of it does to the colour of what lies under it.
uniform vec3 shallow_color : source_color = vec3(0.86, 0.9, 0.88);
// How fast the water hides its bed, for each metre of depth.
uniform float murk = 16.0;
// How far the ripples bend what is seen through them.
uniform float bending = 0.05;
uniform vec3 foam_color : source_color = vec3(0.94, 0.98, 0.96);
uniform float roughness = 0.06;
// How lively the small ripples that catch the light are.
uniform float ripple_detail = 0.6;
uniform float foam_amount = 1.0;
uniform float rain_speckle = 0.0;

const float WET = 0.0008;

varying vec2 course;
varying float depth;
varying vec2 current;
varying float foam_here;
// How sharply the current changes from one cell to the next: high where a stream lands or the water breaks.
varying float churn;

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

// Soft blotchy noise from 0 to 1.
float blotch(vec2 at) {
	vec2 cell = floor(at);
	vec2 inside = fract(at);
	inside = inside * inside * (3.0 - 2.0 * inside);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), inside.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), inside.x), inside.y);
}

varying float outer;

void vertex() {
	ivec2 cell = ivec2(UV);
	ivec2 last = textureSize(water_map, 0) - 1;
	// The last few rows out in the road thin away to nothing, so that deep water never shows where the grid stops.
	outer = 1.0 - smoothstep(float(last.y) - 12.0, float(last.y) - 1.0, UV.y);
	vec4 here = texelFetch(water_map, cell, 0);
	float bed = texelFetch(bed_map, cell, 0).r;
	const ivec2 SIDES[4] = ivec2[4](ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1));
	float around[4];
	bool around_wet[4];
	float wet_total = 0.0;
	vec2 flows[4];
	float wet_count = 0.0;
	for (int i = 0; i < 4; i++) {
		ivec2 side = clamp(cell + SIDES[i], ivec2(0), last);
		vec4 there = texelFetch(water_map, side, 0);
		float side_depth = there.r;
		flows[i] = side_depth > WET ? there.gb / side_depth : vec2(0.0);
		around[i] = texelFetch(bed_map, side, 0).r + side_depth;
		around_wet[i] = side_depth > WET;
		if (around_wet[i]) {
			wet_total += around[i];
			wet_count += 1.0;
		}
	}
	float surface;
	if (here.r > WET) {
		surface = bed + here.r;
		current = here.gb / here.r;
		foam_here = here.a;
		depth = here.r;
	} else {
		// Dry here. Lie level with the water next door, or out of sight.
		surface = wet_count > 0.0 ? min(wet_total / wet_count, bed + 0.002) : bed - 0.02;
		current = vec2(0.0);
		foam_here = 0.0;
		depth = min(surface - bed, 0.0);
	}
	for (int i = 0; i < 4; i++) {
		if (!around_wet[i]) {
			around[i] = surface;
		}
	}
	for (int i = 0; i < 4; i++) {
		if (!around_wet[i]) {
			flows[i] = current;
		}
	}
	churn = length(flows[1] - flows[0]) / (2.0 * cell_size.x) + length(flows[3] - flows[2]) / (2.0 * cell_size.y);
	course = (UV + 0.5) * cell_size + vec2(0.0, offset_min);
	vec3 downstream = TANGENT;
	vec3 outward = cross(vec3(0.0, 1.0, 0.0), downstream);
	// The true slope of the water surface: its waves, jumps and falls.
	NORMAL = normalize(vec3(0.0, 1.0, 0.0)
			- downstream * clamp((around[1] - around[0]) / (2.0 * cell_size.x), -1.5, 1.5)
			- outward * clamp((around[3] - around[2]) / (2.0 * cell_size.y), -1.5, 1.5));
	BINORMAL = outward;
	VERTEX.y = surface;
}

void fragment() {
	vec3 surface_normal = normalize(NORMAL);
	float deep = max(depth, 0.0);
	float speed = length(current);
	// Froude number: above 1 the water is shooting, and its surface is
	// covered in small standing waves locked to the bed.
	float shooting = clamp(speed / sqrt(9.81 * max(deep, 0.002)), 0.0, 2.5);

	// Small ripples carried on the real current. Two copies take turns so
	// the pattern never stretches, however the current varies.
	const float CYCLE = 1.6;
	vec2 wiggle = vec2(0.0);
	float broken = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float phase = fract(flow_time / CYCLE + float(layer) * 0.5);
		float weight = 1.0 - abs(phase * 2.0 - 1.0);
		float turn = floor(flow_time / CYCLE + float(layer) * 0.5);
		vec2 at = course - current * (phase - 0.5) * CYCLE;
		at += vec2(turn * 3.71 + float(layer) * 11.3, turn * 0.37);
		wiggle += weight * vec2(
				1.4 * cos(at.x * 17.0 + at.y * 9.0 + flow_time * 1.1)
				+ cos(at.x * 43.0 - at.y * 27.0 + flow_time * 2.3) + 0.5 * cos(at.x * 97.0 + at.y * 71.0 + 1.7),
				1.4 * cos(at.y * 23.0 - at.x * 11.0 - flow_time * 0.9)
				+ cos(at.y * 61.0 + at.x * 31.0 - flow_time * 1.9) + 0.5 * cos(at.y * 127.0 - at.x * 47.0 + 0.4));
		broken += weight * (0.65 * blotch(at * vec2(38.0, 55.0)) + 0.35 * blotch(at * vec2(110.0, 150.0)));
	}
	// Where the current fans out or folds in, a pattern carried on it would
	// be dragged into rings. There the foam boils where it is instead.
	float boiling = smoothstep(2.0, 6.0, churn);
	if (boiling > 0.0) {
		float boil = 0.0;
		for (int layer = 0; layer < 2; layer++) {
			float beat = flow_time * 3.2 + float(layer) * 0.5;
			float weight = 1.0 - abs(fract(beat) * 2.0 - 1.0);
			vec2 at = course - current * (fract(beat) - 0.5) * 0.05 + vec2(floor(beat) * 1.37, float(layer) * 5.1);
			boil += weight * (0.45 * blotch(at * vec2(48.0, 56.0)) + 0.3 * blotch(at * vec2(120.0, 140.0)) + 0.25 * blotch(at * vec2(290.0, 330.0)));
		}
		broken = mix(broken, boil, boiling);
	}
	// Standing waves: a cross-hatch that stays put on the bed and shimmers.
	vec2 standing = vec2(
			cos(course.x * 58.0 + course.y * 46.0) + cos(course.x * 58.0 - course.y * 46.0 + 1.3)
			+ 0.6 * cos(course.x * 131.0 + course.y * 83.0 + flow_time * 3.1),
			cos(course.y * 46.0 + course.x * 58.0) - cos(course.x * 58.0 - course.y * 46.0 + 1.3)
			+ 0.6 * cos(course.y * 167.0 - course.x * 61.0 - flow_time * 2.7));
	float thick = smoothstep(0.001, 0.008, deep);
	float lively = ripple_detail * thick * (1.0 - 0.7 * boiling) * (0.25 + 0.5 * rain_speckle + 0.3 * clamp(speed, 0.0, 2.0) + 0.6 * foam_here);
	float hatched = ripple_detail * thick * 0.5 * smoothstep(0.6, 1.6, shooting);
	// Raindrops: rings that spread and fade, tilting the surface as they go.
	vec2 drop_grid = course * 42.0;
	vec2 drop_cell = floor(drop_grid);
	float drop_clock = flow_time * 2.2 + hash(drop_cell) * 7.0;
	float drop_turn = floor(drop_clock);
	float drop_age = fract(drop_clock);
	float falls = step(1.0 - rain_speckle * 0.16, hash(drop_cell + drop_turn * 0.173));
	vec2 from_drop = fract(drop_grid) - 0.5 - (vec2(hash(drop_cell + drop_turn), hash(drop_cell - drop_turn)) - 0.5) * 0.4;
	float ring_at = length(from_drop) - drop_age * 0.42;
	float ring = falls * (1.0 - drop_age) * exp(-ring_at * ring_at * 900.0) * smoothstep(0.001, 0.006, deep);
	vec2 ring_tilt = normalize(from_drop + vec2(0.0001)) * ring * sin(ring_at * 90.0);

	vec3 flat_normal = surface_normal;
	surface_normal = normalize(surface_normal
			+ (TANGENT * wiggle.x + BINORMAL * wiggle.y) * 0.1 * lively
			+ (TANGENT * standing.x + BINORMAL * standing.y) * 0.08 * hatched
			+ (TANGENT * ring_tilt.x + BINORMAL * ring_tilt.y) * 0.9);
	NORMAL = surface_normal;

	// White water, where the simulation says the surface is breaking. It is
	// torn into patches that ride the current.
	float foam = 0.9 * smoothstep(0.3, 0.9, foam_here * foam_amount * (0.2 + 0.9 * broken)) * smoothstep(0.0005, 0.003, deep);

	// What lies under the water, seen through it: bent by the ripples,
	// dimmed and stained the more water there is in the way.
	float wet = smoothstep(-0.0005, 0.0025, depth);
	vec2 bend = (surface_normal.xy - flat_normal.xy) * bending * clamp(deep / 0.02, 0.0, 1.0);
	vec3 behind = texture(screen_behind, clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999))).rgb;
	float clear = exp(-deep * murk);
	vec3 seen = behind * mix(vec3(1.0), shallow_color, wet) * clear;
	ALBEDO = mix(deep_color * (1.0 - clear), foam_color, foam);
	EMISSION = seen * (1.0 - foam) + foam_color * foam * 0.12;
	// Past the shore there is no water at all: only the street shows.
	ALPHA = wet * outer;
	ROUGHNESS = mix(roughness, 0.85, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
