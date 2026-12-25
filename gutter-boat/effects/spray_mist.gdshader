shader_type spatial;
// A puff of mist: water broken so fine that it hangs in the air. Soft all
// the way out, wispy, and gone where it touches anything solid, so no puff
// is ever seen cut off by the road.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

global uniform vec4 daylight : source_color;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;

varying float which;

void vertex() {
	which = fract(float(INSTANCE_ID) * 0.6180339);
}

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	float wisps = texture(grain, UV * 0.45 + vec2(which * 3.1, which * 1.7)).r;
	float solid = smoothstep(1.0, 0.1, length(from_middle) + (wisps - 0.5) * 0.9);
	// How far behind this puff the nearest solid thing is.
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALBEDO = daylight.rgb * mix(0.95, 1.12, wisps);
	ALPHA = solid * COLOR.a * smoothstep(0.0, 0.06, gap);
}
