// Still water: a mirror of what is above it (more so the flatter you look at it), the sun's glitter,
// and, where it is shallow, what lies under it showing through.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled;

uniform float kind = 0.0;                    // 0 the sea, 1 the fountain
uniform bool live = true;
uniform bool mirror_on = false;
uniform sampler2D mirror_tex : filter_linear, repeat_disable;
uniform sampler2D water_n : filter_linear_mipmap_anisotropic, repeat_enable;      // an ocean-spectrum surface (tools/make_water.py)
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(0.0);
uniform vec3 deep = vec3(0.012, 0.065, 0.085);
uniform vec3 shallow = vec3(0.10, 0.34, 0.33);
uniform vec3 amb = vec3(1.0);
uniform vec3 fallback = vec3(0.6);
global uniform vec4 shore;
global uniform float dream_time;

varying vec3 v_world;

float h21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
// the slope of the ripples: travelling sines whose paths are bent by slow noise
vec2 slope(vec2 p, float t) {
	vec2 q = p + 1.3 * vec2(vn(p * 0.19 + t * 0.03), vn(p * 0.19 + 9.1 - t * 0.02));
	vec2 g = vec2(0.0);
	for (int i = 0; i < 8; i++) {
		float fi = float(i), a = fi * 2.2 + 0.6;
		vec2 d = vec2(cos(a), sin(a));
		g += d * cos(dot(d, q) * (0.9 + fi * 1.45) + t * (0.8 + 0.4 * fi) + fi * 1.7) * (0.075 / (1.0 + 0.45 * fi));
	}
	return g;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & uint(524288)) != uint(0)) discard;       // water does not show in its own mirror
	vec3 V = CAMERA_POSITION_WORLD - v_world;
	float dist = length(V);
	V /= dist;
	bool is_pool = kind > 0.5;
	vec2 g;
	if (is_pool) {
		g = slope(v_world.xz * 6.0, dream_time * 1.1) * 0.45 / (1.0 + dist * 0.012);
	} else {
		// the sea: real swell, three sizes of it drifting across one another
		vec2 w1 = texture(water_n, v_world.xz / 37.0 + vec2(0.004, 0.006) * dream_time).rg * 2.0 - 1.0;
		vec2 w2 = texture(water_n, v_world.xz / 9.7 - vec2(0.013, 0.008) * dream_time + 0.31).rg * 2.0 - 1.0;
		vec2 w3 = texture(water_n, v_world.xz / 151.0 + vec2(0.0015, -0.001) * dream_time + 0.67).rg * 2.0 - 1.0;
		g = (w1 * 0.55 + w2 * 0.35 / (1.0 + dist * 0.02) + w3 * 0.5) * 0.24;
	}
	vec3 N = normalize(vec3(-g.x, 1.0, -g.y));
	float F = 0.02 + 0.98 * pow(1.0 - max(dot(N, V), 0.0), 5.0);
	// the world above, in the water (the mirror camera's picture is upside down)
	vec2 muv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + g * (is_pool ? 0.10 : 0.55) / (1.0 + dist * 0.06);
	vec3 refl = (mirror_on && live) ? texture(mirror_tex, clamp(muv, 0.002, 0.998)).rgb : fallback;
	// the sun on it
	float sd = max(dot(reflect(-V, N), sun_dir), 0.0);
	vec3 glint = sun_color * (F * 6.0 + 0.03) * (pow(sd, 900.0) * 40.0 + pow(sd, 50.0) * 0.22);
	// how deep it is here
	float depth = 0.42;
	if (!is_pool) { float s = max(v_world.z - shore.x, 0.0); depth = shore.z * s + shore.w * s * s + shore.y; }
	float dd = max(depth, 0.0);
	float op = 1.0 - exp(-dd * (is_pool ? 1.3 : 1.5));
	vec3 body = mix(shallow, deep, 1.0 - exp(-dd * 0.45)) * (amb + sun_color * 0.5 * max(sun_dir.y, 0.0)) / PI;
	float a = F + (1.0 - F) * op;
	vec3 col = refl * F + glint + body * (1.0 - F) * op;
	if (!is_pool) {
		// where it runs out on the sand: a ragged edge and a line of foam
		float lap = 0.005 + 0.034 * vn(v_world.xz * 0.13 + vec2(dream_time * 0.01, 0.0)) + 0.02 * vn(v_world.xz * 1.1 + vec2(0.0, dream_time * 0.12))
				+ 0.01 * (0.5 + 0.5 * sin(dream_time * 0.6 + v_world.x * 0.21));
		float fl = depth - lap;              // the water gives out a little short of where the sand meets it
		float foam = smoothstep(0.07, 0.0, fl) * smoothstep(0.0, 0.012, fl) * (0.35 + 0.65 * vn(v_world.xz * 11.0)) * 0.9;
		foam += smoothstep(0.42, 0.62, vn(v_world.xz * 0.8 + dream_time * 0.04) * vn(v_world.xz * 3.7 - dream_time * 0.03) + 0.25 * vn(v_world.xz * 17.0))
				* smoothstep(0.45, 0.08, depth) * 0.22;
		vec3 foam_c = (amb * 0.6 + sun_color * max(sun_dir.y, 0.0)) / PI * 0.85;
		col = mix(col, foam_c, foam);
		a = mix(a, 1.0, foam);
		float edge = smoothstep(0.0, 0.014, fl);
		col *= edge;
		a *= edge;
	}
	ALBEDO = col;
	ALPHA = a;
}
