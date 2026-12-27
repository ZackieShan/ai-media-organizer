shader_type spatial;
// Water welling up out of a break in the road: a hump that heaves and folds
// over itself, clear and bent where it is smooth, and white where it breaks
// and all round its foot. Put on the top half of a ball.
render_mode blend_mix, depth_draw_opaque, cull_back, shadows_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_behind : hint_screen_texture, repeat_disable, filter_linear;

varying vec3 own;
varying float swell;

// Lumps that rise in the middle and run out and down the sides.
float lumps(vec3 way) {
	float out_from = acos(clamp(way.y, -1.0, 1.0));
	float round_it = atan(way.z, way.x) / TAU;
	vec2 at = vec2(round_it * 2.0, out_from * 0.35 - TIME * 0.55);
	return textureLod(grain, at, 0.0).r * 0.65 + textureLod(grain, at * vec2(2.0, 2.3) + 0.3, 0.0).r * 0.35;
}

void vertex() {
	own = normalize(VERTEX);
	float near_top = smoothstep(0.9, 1.0, own.y);
	swell = mix(lumps(own), 0.5, near_top);
	VERTEX *= 1.0 + (swell - 0.5) * 0.9;
}

void fragment() {
	float e = 0.03;
	float here = lumps(own);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.01), own));
	vec3 down = cross(own, side);
	float a = lumps(normalize(own + side * e)) - here;
	float b = lumps(normalize(own + down * e)) - here;
	vec3 bent = normalize(own - side * a * 4.0 - down * b * 4.0);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bent, 0.0)).xyz);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float white = smoothstep(0.5, 0.72, here + (1.0 - own.y) * 0.28 - 0.04);
	vec3 behind = textureLod(screen_behind, SCREEN_UV - NORMAL.xy * 0.03, 0.0).rgb;
	ALBEDO = vec3(0.86, 0.9, 0.92) * white * 0.9;
	EMISSION = behind * mix(vec3(0.7, 0.76, 0.75), vec3(0.95), facing) * (1.0 - white);
	ROUGHNESS = mix(0.05, 0.7, white);
	SPECULAR = mix(0.6, 0.2, white);
	// It has no hard edge where it meets the water it stands in.
	ALPHA = smoothstep(0.0, 0.3, own.y + (here - 0.5) * 0.4);
}
