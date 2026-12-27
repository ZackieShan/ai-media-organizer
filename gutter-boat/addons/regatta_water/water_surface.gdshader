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
uniform float bank_fade_rows = 0.0;
uniform float flow_time = 0.0;

uniform sampler2D ripple_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D air_map : filter_linear, repeat_disable;
uniform bool has_air = false;
uniform vec2 uniform_air = vec2(0.0);
uniform bool local_reflections = true;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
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
varying vec3 weather;
varying float depth;
varying vec2 current;
varying float foam_here;
// How sharply the current changes from one cell to the next: high where a stream lands or the water breaks.
varying float churn;
varying float curl;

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
	outer = bank_fade_rows > 1.0 ? 1.0 - smoothstep(float(last.y) - bank_fade_rows, float(last.y) - 1.0, UV.y) : 1.0;
	weather = has_air ? textureLod(air_map, (UV + 0.5) / vec2(last + 1), 0.0).rgb : vec3(uniform_air, 1.0);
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
	vec2 du = (flows[1] - flows[0]) / (2.0 * cell_size.x);
	vec2 dv = (flows[3] - flows[2]) / (2.0 * cell_size.y);
	churn = length(du) + length(dv);
	curl = du.y - dv.x;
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

// Linear eye depth for both Vulkan and Compatibility clip conventions.
float eye_depth(vec2 uv, mat4 inv_proj, float clip_far) {
	float z = mix(clip_far, 1.0, textureLod(scene_depth, uv, 0.0).r);
	return -(inv_proj[2].z * z + inv_proj[3].z)
			/ max(inv_proj[2].w * z + inv_proj[3].w, 1e-6);
}

vec2 project_uv(vec3 point, mat4 proj) {
	vec4 clip = proj * vec4(point, 1.0);
	return clip.xy / max(clip.w, 1e-6) * 0.5 + 0.5;
}

// Trace nearby opaque geometry (hull, curb, stones). Fade back to the
// environment at screen edges, on a miss or across a depth discontinuity.
vec4 trace_local(vec3 origin, vec3 ray, mat4 proj, mat4 inv_proj, float clip_far, float blur) {
	// March in homogeneous coordinates. Only divide at a depth probe.
	vec4 base = proj * vec4(origin, 1.0);
	vec4 direction = proj * vec4(ray, 0.0);
	float travel = 0.006;
	float previous = 0.0;
	for (int i = 0; i < 15; i++) {
		vec4 clip = base + direction * travel;
		if (max(abs(clip.x), abs(clip.y)) >= clip.w) {
			break;
		}
		vec2 uv = clip.xy * (0.5 / clip.w) + 0.5;
		float gap = -(origin.z + ray.z * travel) - eye_depth(uv, inv_proj, clip_far);
		if (gap > 0.0) {
			for (int j = 0; j < 5; j++) {
				float trial = (previous + travel) * 0.5;
				clip = base + direction * trial;
				vec2 probe = clip.xy * (0.5 / clip.w) + 0.5;
				float hit = -(origin.z + ray.z * trial) - eye_depth(probe, inv_proj, clip_far);
				if (hit > 0.0) {
					travel = trial;
					gap = hit;
					uv = probe;
				} else {
					previous = trial;
				}
			}
			vec2 border = min(uv, 1.0 - uv);
			float weight = smoothstep(0.0, 0.06, min(border.x, border.y));
			weight *= 1.0 - smoothstep(0.015, 0.095, gap / (1.0 + travel));
			weight *= 1.0 - smoothstep(3.0, 7.0, travel);
			// Widen the reflection footprint with path length. Use three
			// local samples instead of generating a full screen mip chain.
			vec2 radius = vec2(0.53, 1.0) * min(0.004, blur * blur * travel / max(-origin.z, 0.1));
			vec3 reflected = textureLod(screen_behind, uv, 0.0).rgb * 0.5
					+ textureLod(screen_behind, uv + radius, 0.0).rgb * 0.25
					+ textureLod(screen_behind, uv - radius, 0.0).rgb * 0.25;
			return vec4(reflected, weight * 0.94);
		}
		previous = travel;
		travel *= 1.66;
	}
	return vec4(0.0);
}

// A band-limited packet of capillary waves. Fixed propagation directions
// let a gust change the amplitude without rotating the entire pattern.
vec2 wave(vec2 pos, vec2 k, float omega, vec2 wind, float footprint) {
	vec2 dir = normalize(k);
	float response = max(0.0, dot(dir, wind));
	float resolved = 1.0 - smoothstep(1.0, 3.0, footprint * length(k));
	return dir * cos(dot(k, pos) - omega * flow_time) * resolved * response;
}

// Two offset populations of impacts. Their radii stay within their cells.
// Each generates a fading train of rings instead of a single bright pixel.
vec2 impacts(vec2 grid, float time, float rain) {
	vec2 cell = floor(grid);
	float clock = time + hash(cell) * 9.0;
	float age = fract(clock);
	vec2 key = cell + floor(clock) * vec2(0.73, 1.13);
	float falls = step(1.0 - rain, hash(key + 2.1));
	vec2 delta = fract(grid) - 0.5 - (vec2(hash(key), hash(key + 13.7)) - 0.5) * 0.2;
	float r = length(delta);
	float front = r - 0.4 * age;
	float envelope = exp(-front * front * 115.0) * (1.0 - smoothstep(0.33, 0.4, r));
	return delta / max(r, 0.01) * sin(front * 80.0) * envelope * falls
			* smoothstep(0.0, 0.06, age) * (1.0 - age);
}

void fragment() {
	vec2 dx = dFdx(course);
	vec2 dy = dFdy(course);
	float footprint = max(length(dx), length(dy));
	if (depth <= -0.0005 || outer <= 0.0) {
		discard;
	}
	vec3 surface_normal = normalize(NORMAL);
	float deep = max(depth, 0.0);
	float speed = length(current);
	// Froude number: above 1 the water is shooting, and its surface is
	// covered in small standing waves locked to the bed.
	float shooting = clamp(speed / sqrt(9.81 * max(deep, 0.002)), 0.0, 2.5);

	// Flow mapping in two staggered phases. Short local residence
	// limits stretching. Rotate each packet by the resolved water curl.
	float boiling = smoothstep(1.6, 9.0, churn);
	float spin = clamp(curl, -9.0, 9.0);
	vec2 wiggle = vec2(0.0);
	float broken = 0.0;
	const float CYCLE = 0.63;
	for (int layer = 0; layer < 2; layer++) {
		float beat = flow_time / CYCLE + float(layer) * 0.5;
		float phase = fract(beat);
		float weight = smoothstep(0.0, 1.0, 1.0 - abs(phase * 2.0 - 1.0));
		float age = (phase - 0.5) * CYCLE;
		vec2 at = course - current * age / (1.0 + abs(age) * churn * 0.36);
		vec2 shift = vec2(0.317, 0.713) * floor(beat) + vec2(0.51, 0.19) * float(layer);
		const mat2 ROT = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
		vec2 broad = textureGrad(ripple_map, at * 0.86 + shift, dx * 0.86, dy * 0.86).rg * 2.0 - 1.0;
		vec2 small = textureGrad(ripple_map, ROT * (at * 2.6) + shift + broad * 0.012,
				ROT * (dx * 2.6), ROT * (dy * 2.6)).rg * 2.0 - 1.0;
		vec2 packet = broad + transpose(ROT) * small * (0.43 + 0.4 * boiling);
		wiggle += weight * (packet + vec2(-packet.y, packet.x) * (age * spin * 0.5));
		if (foam_here > 0.1) {
			broken += weight * (0.62 * blotch(at * vec2(42.0, 56.0))
					+ 0.38 * blotch(at * vec2(170.0, 195.0)));
		}
	}
	float thick = smoothstep(0.001, 0.008, deep);
	float rain = rain_speckle * weather.z;
	vec2 wind = weather.xy - current;
	float fine = 1.0 - smoothstep(0.002, 0.008, footprint);
	vec2 capillary = wave(course, vec2(186.0, 69.0), 49.9, wind, footprint)
			+ wave(course, vec2(-159.0, 103.0), 48.5, wind, footprint)
			+ wave(course, vec2(73.0, -231.0), 58.3, wind, footprint)
			+ wave(course, vec2(-112.0, -193.0), 54.7, wind, footprint)
			+ wave(course, vec2(47.0, 266.0), 63.8, wind, footprint);
	vec2 drops = vec2(0.0);
	if (fine > 0.0 && rain > 0.0) {
		drops = impacts(course * 9.0, flow_time * 3.45, rain)
				+ impacts(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * course * 15.0 + 0.47,
						flow_time * 4.85, rain) * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	}
	float lively = 0.23 * rain + 0.25 * min(speed, 1.8) + 0.11 * foam_here + 0.12 * boiling;
	vec2 slopes = wiggle * lively;
	slopes += capillary * (0.022 / (1.0 + length(wind) * 0.17));
	slopes += 0.31 * fine * drops;
	// Locally steepen the surface at fast transitions, not across an entire channel.
	slopes *= thick * ripple_detail * (1.0 + 0.4 * boiling * smoothstep(0.7, 1.5, shooting));
	surface_normal = normalize(surface_normal + TANGENT * slopes.x + BINORMAL * slopes.y);

	float foam = 0.94 * smoothstep(0.23, 0.83, foam_here * foam_amount * (0.15 + 1.1 * broken)) * thick;
	float wet = smoothstep(-0.0005, 0.0025, depth);
	// Thin meniscus against the hull and the curb. Depth is in metres,
	// so the contact band shrinks naturally into the distance.
	float gap = eye_depth(SCREEN_UV, INV_PROJECTION_MATRIX, CLIP_SPACE_FAR) + VERTEX.z;
	float contact = (1.0 - smoothstep(0.0, 0.009, gap)) * thick;
	surface_normal = normalize(mix(surface_normal, normalize(surface_normal + VIEW * 0.18), contact));
	NORMAL = surface_normal;
	float cosine = clamp(dot(surface_normal, VIEW), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - cosine, 5.0);
	// Snell refraction into water. Limit thickness at submerged geometry
	// and reject offsets that land in front of the surface.
	vec3 ray = refract(-VIEW, surface_normal, 1.0 / 1.333);
	float path = deep / max(-dot(ray, surface_normal), 0.3);
	vec2 target = project_uv(VERTEX + ray * path, PROJECTION_MATRIX);
	vec2 uv = mix(SCREEN_UV, target, clamp(bending * 20.0, 0.0, 2.0));
	// Shorten the ray smoothly near an edge. Clamping to the last
	// texel stretches that row over the foreground.
	vec2 edge = min(SCREEN_UV, 1.0 - SCREEN_UV);
	vec2 offset = uv - SCREEN_UV;
	uv = SCREEN_UV + offset * edge / (edge + abs(offset) + vec2(1e-6));
	float behind = eye_depth(uv, INV_PROJECTION_MATRIX, CLIP_SPACE_FAR) + VERTEX.z;
	uv = mix(SCREEN_UV, uv, smoothstep(0.0, 0.004, behind));
	float thickness = min(path, max(0.0, eye_depth(uv, INV_PROJECTION_MATRIX, CLIP_SPACE_FAR) + VERTEX.z) / max(-ray.z, 0.1));
	vec3 transmission = exp(-thickness * murk * vec3(1.30, 0.94, 0.88));
	vec3 seen = textureLod(screen_behind, uv, 0.0).rgb * mix(vec3(1.0), shallow_color, wet) * transmission;
	seen *= 1.0 - 0.32 * contact;
	ALBEDO = mix(deep_color * (1.0 - transmission), foam_color, foam);
	EMISSION = seen * (1.0 - foam) * (1.0 - fresnel) + foam_color * foam * 0.1;
	ALPHA = wet * outer;
	ROUGHNESS = mix(clamp(roughness + 0.025 * rain + 0.008 * min(8.0, length(wind)) + boiling * 0.06, 0.02, 1.0), 0.85, foam);
	SPECULAR = 0.35;
	METALLIC = 0.0;
	RADIANCE = vec4(0.0);
	if (local_reflections && fresnel > 0.021 && foam < 0.8 && cosine > 0.0) {
		vec4 hit = trace_local(VERTEX, reflect(-VIEW, surface_normal), PROJECTION_MATRIX, INV_PROJECTION_MATRIX, CLIP_SPACE_FAR, ROUGHNESS);
		RADIANCE = vec4(hit.rgb, hit.a * (1.0 - foam));
	}
}
