shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Stylized water. The mesh is a strip lying along the gutter. The vertex
// stage lifts it to the water level and adds the same waves the physics
// uses. The fragment stage colours it by depth and carries ripples and foam
// along the current. With glassy at 1 the surface is smooth and wet: clear
// where it is shallow, tinted where it is deep, mirror-bright at a low angle.
// With glassy at 0 every facet is shaded flat, for a chunky low-poly look.
// Uses no screen or depth textures, so it runs on the Compatibility renderer.

// Each vertex carries UV = (distance along the gutter, offset from the curb)
// in metres, TANGENT = the downstream direction, UV2.x = height of the ground above the gutter's low line and
// UV2.y = the square root of the street's slope there.

// How obstacles bend the flow, baked by the flow field into one texture:
// red depth scale, green speed scale, blue roughness, alpha side push.
uniform sampler2D flow_map : filter_linear, repeat_disable;
uniform vec2 flow_map_size = vec2(406.0, 22.0);
uniform float flow_map_cell = 0.1;

// Places where water joins or leaves the gutter: where each starts, how far
// it takes to mix in, and the depth it adds from there on down.
const int INFLOWS = 8;
uniform float inflow_start[INFLOWS];
uniform float inflow_mix[INFLOWS];
uniform float inflow_amount[INFLOWS];
uniform float depth_floor = 0.003;

uniform float water_level = 0.07;
uniform float flow_speed = 1.9;
uniform float flow_time = 0.0;
uniform float depth_speed_exponent = 0.667;
// The constant in front of Manning's formula: surface speed factor over roughness.
uniform float manning = 62.5;

uniform float wave_height = 0.008;
uniform float wave_depth_limit = 0.35;
uniform float riffle_length = 0.85;
uniform float chop_length = 0.47;
uniform float chop_speed = 1.3;
uniform float ripple_share = 0.3;
uniform float ripple_length = 0.41;

uniform vec3 deep_color : source_color = vec3(0.08, 0.47, 0.6);
uniform vec3 shallow_color : source_color = vec3(0.42, 0.8, 0.76);
uniform vec3 foam_color : source_color = vec3(0.94, 0.98, 0.96);
uniform float deep_depth = 0.07;
uniform float opacity_deep = 0.9;
uniform float opacity_shallow = 0.55;
uniform float shore_foam_depth = 0.005;
uniform float streak_amount = 0.28;
uniform float streak_length = 0.32;
uniform float streak_width = 0.045;
uniform float streak_strength = 0.6;
uniform float roughness = 0.22;
uniform float facet_contrast = 0.5;
// 1 is smooth, glossy water. 0 is flat-shaded facets.
uniform float glassy = 1.0;
// How lively the small ripples that catch the light are.
uniform float ripple_detail = 0.6;
uniform float white_water_threshold = 0.9;
uniform float rain_speckle = 0.0;
uniform float sparkle = 0.0;

// Splashes and ripples, the same ones the flow field feels.
const int PULSES = 8;
// origin x, origin z, direction x, direction z
uniform vec4 pulse_shape[PULSES];
// distance travelled, height now, crest thickness, half length (0 for a ring)
uniform vec4 pulse_state[PULSES];
uniform float pulse_full_depth = 0.02;

varying vec2 course;
varying float still_depth;
varying float pulse_lift;
varying float local_level;
varying float root_slope;

vec4 flow_at(vec2 at) {
	return textureLod(flow_map, (at / flow_map_cell + 0.5) / flow_map_size, 0.0);
}

float wave_at(float distance_along, float offset, float depth, float extra_roughness) {
	float height = min(wave_height, depth * wave_depth_limit) * (1.0 + extra_roughness);
	float riffle = sin(TAU * distance_along / riffle_length + offset * 2.0);
	float chop = sin(TAU * (distance_along - chop_speed * flow_time) / chop_length - offset * 5.0);
	float ripple = sin(TAU * (distance_along - flow_speed * flow_time) / ripple_length + offset * 17.0);
	return height * (0.6 * riffle + 0.4 * chop + ripple_share * ripple);
}

float pulses_at(vec2 at) {
	float total = 0.0;
	for (int i = 0; i < PULSES; i++) {
		float height = pulse_state[i].y;
		if (height <= 0.0) {
			continue;
		}
		vec2 from_origin = at - pulse_shape[i].xy;
		float thickness = pulse_state[i].z;
		float crest;
		if (pulse_state[i].w <= 0.0) {
			float miss = length(from_origin) - pulse_state[i].x;
			crest = exp(-miss * miss / (thickness * thickness));
		} else {
			vec2 direction = pulse_shape[i].zw;
			float along = dot(from_origin, direction);
			float across_squared = max(dot(from_origin, from_origin) - along * along, 0.0);
			float miss = along - pulse_state[i].x;
			float half_length = pulse_state[i].w;
			crest = exp(-miss * miss / (thickness * thickness))
					* exp(-across_squared / (half_length * half_length));
		}
		total += height * crest;
	}
	return total;
}

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

// Foam streaks: dashes laid out in lanes, each in its own cell.
float streaks(vec2 at) {
	vec2 grid = at / vec2(streak_length * 2.2, streak_width * 2.0);
	vec2 cell = floor(grid);
	if (hash(cell) > streak_amount) {
		return 0.0;
	}
	vec2 inside = fract(grid) - 0.5;
	float slide = (hash(cell + 7.3) - 0.5) * 0.5;
	float along = abs(inside.x - slide) * 2.2;
	float across = abs(inside.y) * 2.0;
	// A shard with pointed ends, like a chip of foam.
	return smoothstep(0.5, 0.44, along + across * 0.55);
}

// Still water level above the gutter's low line at a spot on the course.
float level_at(vec2 at, vec4 flow) {
	float added = 0.0;
	for (int i = 0; i < INFLOWS; i++) {
		added += inflow_amount[i] * smoothstep(inflow_start[i], inflow_start[i] + inflow_mix[i], at.x);
	}
	return max(water_level + added, depth_floor) * flow.r;
}

// Height of the moving surface above the gutter's low line.
float surface_at(vec2 at, float ground, vec2 world_xz) {
	vec4 flow = flow_at(at);
	float level = level_at(at, flow);
	float depth = max(level - ground, 0.0);
	return level + wave_at(at.x, at.y, depth, flow.b)
			+ pulses_at(world_xz) * clamp(depth / pulse_full_depth, 0.0, 1.0);
}

void vertex() {
	course = UV;
	vec4 flow = flow_at(UV);
	local_level = level_at(UV, flow);
	root_slope = UV2.y;
	still_depth = local_level - UV2.x;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pulse_lift = pulses_at(world.xz) * clamp(still_depth / pulse_full_depth, 0.0, 1.0);
	float here = local_level + wave_at(UV.x, UV.y, max(still_depth, 0.0), flow.b) + pulse_lift;
	// The slope of the surface, from a little way downstream and a little way out.
	const float STEP = 0.025;
	vec3 downstream = TANGENT;
	vec3 outward = cross(vec3(0.0, 1.0, 0.0), downstream);
	float ahead = surface_at(UV + vec2(STEP, 0.0), UV2.x, world.xz + downstream.xz * STEP);
	float aside = surface_at(UV + vec2(0.0, STEP), UV2.x, world.xz + outward.xz * STEP);
	NORMAL = normalize(vec3(0.0, 1.0, 0.0)
			- downstream * clamp((ahead - here) / STEP, -1.0, 1.0)
			- outward * clamp((aside - here) / STEP, -1.0, 1.0));
	BINORMAL = outward;
	VERTEX.y += here;
}

void fragment() {
	// Chunky water has one flat normal per facet, turned to face the camera.
	// Glassy water keeps the smooth slope worked out for each corner.
	vec3 facet_normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (facet_normal.z < 0.0) {
		facet_normal = -facet_normal;
	}
	vec3 surface_normal = normalize(mix(facet_normal, normalize(NORMAL), glassy));

	float depth = max(still_depth, 0.0);
	float deepness = clamp(depth / deep_depth, 0.0, 1.0);
	vec4 flow = flow_at(course);
	// Manning's formula, the same as the flow field uses.
	float speed = manning * pow(min(depth, local_level), depth_speed_exponent) * root_slope * flow.g;

	// Carry the streaks downstream at the local speed. Two copies take turns
	// so the pattern never stretches, however the speed varies from place to place.
	const float CYCLE = 3.0;
	float foam = 0.0;
	vec2 wiggle = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float phase = fract(flow_time / CYCLE + float(layer) * 0.5);
		float weight = 1.0 - abs(phase * 2.0 - 1.0);
		float turn = floor(flow_time / CYCLE + float(layer) * 0.5);
		vec2 at = vec2(course.x - speed * (phase - 0.5) * CYCLE, course.y);
		at += vec2(turn * 3.71 + float(layer) * 11.3, turn * 0.37);
		foam += streaks(at) * weight;
		// Small ripples riding the current, to catch the light.
		// Slow swells a hand wide, and fine ones on top of them.
		wiggle += weight * vec2(
				1.4 * cos(at.x * 17.0 + at.y * 9.0 + flow_time * 1.1)
				+ cos(at.x * 43.0 - at.y * 27.0 + flow_time * 2.3) + 0.5 * cos(at.x * 97.0 + at.y * 71.0 + 1.7),
				1.4 * cos(at.y * 23.0 - at.x * 11.0 - flow_time * 0.9)
				+ cos(at.y * 61.0 + at.x * 31.0 - flow_time * 1.9) + 0.5 * cos(at.y * 127.0 - at.x * 47.0 + 0.4));
	}
	float lively = ripple_detail * glassy * smoothstep(0.002, 0.015, depth)
			* (0.3 + 0.5 * rain_speckle + 0.6 * clamp(flow.b, 0.0, 1.5) + 0.25 * clamp(speed, 0.0, 2.0));
	surface_normal = normalize(surface_normal + (TANGENT * wiggle.x + BINORMAL * wiggle.y) * 0.11 * lively);
	NORMAL = surface_normal;
	foam *= streak_strength * smoothstep(0.004, 0.02, depth);
	foam = max(foam, (1.0 - smoothstep(0.0, shore_foam_depth, depth)) * mix(1.0, 0.5, glassy));
	// Rough water below chutes and drops breaks up into white water.
	float churn = hash(floor(vec2(course.x - flow_time * speed * 0.5, course.y) * vec2(9.0, 14.0)));
	float white_water = smoothstep(white_water_threshold * 0.5, white_water_threshold * 1.4, flow.b);
	foam = max(foam, white_water * smoothstep(0.25, 0.75, churn + white_water * 0.4)
			* smoothstep(0.004, 0.02, depth));
	// Raindrops speckle the surface: small dots that come and go.
	vec2 drop_grid = course * 55.0;
	vec2 drop_cell = floor(drop_grid);
	float drop_turn = floor(flow_time * 9.0 + hash(drop_cell) * 9.0);
	float drop = step(1.0 - rain_speckle * 0.06, hash(drop_cell + drop_turn * 0.173));
	float drop_reach = length(fract(drop_grid) - 0.5);
	// Dots on chunky water, little rings on glassy water.
	drop *= (1.0 - smoothstep(0.2, 0.4, drop_reach)) * mix(1.0, smoothstep(0.12, 0.24, drop_reach), glassy);
	foam = max(foam, drop * 0.75 * smoothstep(0.002, 0.01, depth));
	// The crest of a poke ring or dragged wave shows as foam.
	foam = max(foam, 0.8 * smoothstep(0.005, 0.011, pulse_lift));
	foam = clamp(foam, 0.0, 1.0);

	vec3 water = mix(shallow_color, deep_color, deepness);
	// Push each facet lighter or darker by how it tilts, so the chunks read.
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(facet_normal, 0.0)).xyz;
	float tilt = clamp(dot(world_normal.xz, vec2(0.55, -0.83)) * 9.0, -1.0, 1.0);
	water *= 1.0 + tilt * facet_contrast * 0.35 * (1.0 - glassy);
	ALBEDO = mix(water, foam_color, foam);
	// Seen at a low angle, water stops being see-through and turns into a mirror.
	float grazing = pow(1.0 - clamp(dot(surface_normal, VIEW), 0.0, 1.0), 4.0) * glassy;
	float body = mix(mix(opacity_shallow, opacity_deep, deepness), 1.0, grazing * 0.5);
	ALPHA = mix(body, 0.96, foam);
	// Sun glints: small diamonds of light that wink on and off.
	vec2 glint_grid = vec2(course.x - speed * flow_time * 0.3, course.y) * vec2(34.0, 46.0);
	vec2 glint_cell = floor(glint_grid);
	float glint_turn = floor(flow_time * 6.0 + hash(glint_cell + 3.1) * 6.0);
	float glint = step(1.0 - sparkle * 0.05, hash(glint_cell + glint_turn * 0.291));
	vec2 glint_at = abs(fract(glint_grid) - 0.5);
	glint *= 1.0 - smoothstep(0.2, 0.45, glint_at.x + glint_at.y);
	glint *= smoothstep(0.006, 0.02, depth) * (1.0 - glassy);
	ALBEDO = mix(ALBEDO, vec3(1.0, 0.98, 0.9), glint);
	// Foam glows a little so it stays bright on a dark day.
	EMISSION = foam_color * foam * 0.25 + vec3(1.0, 0.96, 0.8) * glint * 1.2;
	ROUGHNESS = mix(roughness, 0.9, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
