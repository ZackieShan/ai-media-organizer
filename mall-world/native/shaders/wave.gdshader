// The wave behind the mall: water as tall as a skyscraper, stopped.
//
// It is shaded the way deep water is: almost all of what you see is the sky thrown back off it (Fresnel), with the
// real sky panorama as the thing reflected; under that the body of the water, dark where it is thick and green-gold
// where the sun behind it comes through the thin lip; foam drawn up the face in streaks and torn off the crest as
// spray; and the air between you and it, which is what makes it look as far away and as big as it is.
// The surface detail comes from an ocean-spectrum height field (tools/make_water.py), stretched up the face.
shader_type spatial;
// drawn with the see-through things, so that the spray can be soft; it writes depth so that it still hides what is behind it
render_mode unshaded, cull_disabled, fog_disabled, blend_mix, depth_draw_always;

uniform sampler2D water_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D water_f : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pano : filter_linear_mipmap, repeat_enable;
uniform float sky_turn = 0.0;
uniform float sky_gain = 1.6;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(7.0, 6.3, 5.18);
uniform float prof_len = 640.0;          // metres from the foot of the wave to the tip of its lip, along its face
uniform float crest = 432.0;
uniform float air = 0.00015;             // how fast things fade into the haze, per metre

varying vec3 v_world;
varying vec3 v_normal;

vec3 sky_at(vec3 d, float lod) {
	d.y = abs(d.y) * 0.97 + 0.03;
	d = normalize(d);
	float a = atan(d.x, -d.z) + sky_turn;
	vec3 c = textureLod(pano, vec2(a / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI), lod).rgb;
	return c / (1.0 + c / 2.6) * sky_gain;
}

float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// (a few of the spray's corners have no direction of their own)
	vec3 n = NORMAL;
	if (!(dot(n, n) > 1e-6)) n = vec3(0.0, 0.0, 1.0);
	NORMAL = normalize(n);
	v_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float t = 1.0 - UV.y;                                      // (the exporter stores v downward)
	vec3 Vv = CAMERA_POSITION_WORLD - v_world;
	float dist = length(Vv);
	vec3 V = Vv / dist, L = normalize(sun_dir);
	vec3 Ng = normalize(v_normal);
	if (dot(Ng, V) < 0.0) Ng = -Ng;
	float back = pow(max(dot(-V, L), 0.0), 2.0);                       // looking toward the sun
	vec3 horizon = sky_at(vec3(-V.x, 0.05, -V.z), 5.0);                  // what the air between is the colour of
	vec3 up_light = sky_at(vec3(0.0, 1.0, 0.0), 8.0) * 0.6 + horizon * 0.4;
	float aer = 1.0 - exp(-dist * air);

	if (t >= 1.999) {
		// spray: water in the air, lit from behind
		float u = fract(t - 0.0005), along = v_world.x;
		bool blown = t >= 2.999;
		vec3 f1 = texture(water_f, vec2(along / 140.0, u * 0.9 + along / 900.0)).rgb;
		vec3 f2 = texture(water_f, vec2(along / 37.0 + 0.3, u * 2.3)).rgb;
		vec3 f3 = texture(water_f, vec2(along / 9.0, u * 5.0 + 0.6)).rgb;
		float body = f1.r * 0.55 + f2.b * 0.4 + f2.g * 0.35 + f3.g * 0.25;
		float al = pow(1.0 - u, blown ? 1.2 : 1.7) * smoothstep(0.30, 0.85, body + (1.0 - u) * 0.75) * (blown ? 0.8 : 0.95);
		ALPHA = clamp(al, 0.0, 1.0);
		vec3 c = vec3(0.90, 0.93, 0.95) * (up_light * 0.6 + sun_color * (0.03 + 0.22 * back + (blown ? 0.10 : 0.0)));
		ALBEDO = mix(c, horizon, aer * 0.8);
	} else {
		float tf = min(t, 1.0);
		bool top = t > 1.0;
		vec3 T = normalize(vec3(1.0, 0.0, 0.0) - Ng * Ng.x), B = cross(Ng, T);
		vec2 p = vec2(v_world.x, t * prof_len);
		// the skin of the water: three sizes of swell, each longer up the face than across it
		vec2 n1 = texture(water_n, p / vec2(170.0, 520.0)).rg * 2.0 - 1.0;
		vec2 n2 = texture(water_n, p / vec2(47.0, 130.0) + vec2(0.37, 0.11)).rg * 2.0 - 1.0;
		vec2 n3 = texture(water_n, p / vec2(11.0, 26.0) + vec2(0.71, 0.53)).rg * 2.0 - 1.0;
		vec2 nn = n1 * 0.95 + n2 * 0.7 + n3 * 0.5 / (1.0 + dist * 0.0015);
		vec3 N = normalize(Ng + (T * nn.x + B * nn.y) * (top ? 0.75 : 0.5));
		vec3 f1 = texture(water_f, p / vec2(230.0, 900.0)).rgb;
		vec3 f2 = texture(water_f, p / vec2(61.0, 250.0) + vec2(0.5, 0.2)).rgb;
		vec3 f3 = texture(water_f, p / vec2(17.0, 64.0)).rgb;

		float ndv = max(dot(N, V), 0.0);
		float F = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
		float lit = smoothstep(-0.05, 0.25, dot(Ng, L));                // does the sun reach this side at all
		// the water itself: dark and blue where it is thick, green where it thins toward the lip
		float thin = smoothstep(0.42, 1.0, tf);
		vec3 water = mix(vec3(0.004, 0.030, 0.046), vec3(0.012, 0.115, 0.125), pow(tf, 1.5));
		vec3 col = water * up_light * 1.7;
		// the sun through it
		vec3 through = sun_color * mix(vec3(0.004, 0.10, 0.10), vec3(0.035, 0.24, 0.17), thin) * thin * thin
				* (0.14 + 1.0 * back) * (0.45 + 1.0 * f1.r) * (0.7 + 0.6 * f2.b);
		if (top) through = sun_color * vec3(0.03, 0.22, 0.20) * 0.5;
		col += through;
		// the sky in it
		vec3 R = reflect(-V, N);
		// (where the face leans out over you it mirrors the sea under it, not the sky)
		vec3 below = (vec3(0.010, 0.055, 0.07) * up_light * 2.0 + horizon * 0.10);
		vec3 mirrored = mix(below, sky_at(R, 1.5 + 2.0 * (1.0 - ndv)), smoothstep(-0.12, 0.10, R.y));
		col = mix(col, mirrored, F * 0.9);
		// the sun on it, where the sun reaches
		vec3 H = normalize(L + V);
		float ndh = max(dot(N, H), 0.0), a2 = 0.022;
		float dd = ndh * ndh * (a2 - 1.0) + 1.0;
		col += sun_color * lit * max(dot(N, L), 0.0) * (a2 / (PI * dd * dd)) * (0.04 + F) * 0.6;
		col += water * sun_color * lit * max(dot(N, L), 0.0) * 0.5;

		// foam: drawn up the face in long streaks, thick at the foot and along the lip, and all over the top
		float streak = f1.g * 0.6 + f2.g * 0.55 + f3.g * 0.35 + (f2.r - 0.5) * 0.25;
		float lip = smoothstep(0.78, 1.0, tf), foot = smoothstep(0.11, 0.0, tf);
		float much = max(max(lip * lip * 0.8, foot), 0.05 + 0.12 * smoothstep(0.3, 0.8, tf));
		if (top) much = 0.92;
		float th = mix(0.95, 0.10, much);
		float foam = smoothstep(th, th + 0.30, streak) * (0.55 + 0.45 * much);
		float fn = max(dot(N, L), 0.0);
		vec3 foam_c = vec3(0.88, 0.91, 0.93) * (up_light * 0.5 + sun_color * (0.30 * lit * (0.35 + 0.65 * fn) + 0.012)) + through * 1.4;
		col = mix(col, foam_c, foam);

		// the air between, and the mist where it stands in the sea
		col = mix(col, horizon, aer);
		float mist = smoothstep(95.0, 0.0, v_world.y) * (0.35 + 0.4 * f2.b);
		col = mix(col, horizon * 0.8, mist * 0.55);
		ALBEDO = col;
		ALPHA = 1.0;
	}
}
