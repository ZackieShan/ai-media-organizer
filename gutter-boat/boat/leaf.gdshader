shader_type spatial;
render_mode cull_disabled;
// A fallen leaf: a maple, an oak or a beech off the sheet of leaf pictures
// (art/textures/leaves.png), in whatever colour it is given. The sheet is
// evened out to mid grey, so the colour is the game's and the veins and
// blotches are the leaf's.

uniform sampler2D sheet : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 color : source_color = vec3(0.6, 0.35, 0.1);
// 0 maple, 1 oak, 2 beech. Less than nothing: each of many takes its own.
uniform int sort = 0;
// 1 to take the colour each one of many was given.
uniform float own_color = 0.0;
uniform float soak = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float tint_amount = 0.0;

varying flat int which;

void vertex() {
	which = sort >= 0 ? sort : INSTANCE_ID % 3;
}

void fragment() {
	vec4 seen = texture(sheet, vec2((float(which) + clamp(UV.x, 0.004, 0.996)) / 3.0, UV.y));
	vec3 shade = mix(color, COLOR.rgb, own_color) * seen.rgb * 2.0;
	// It turns from the edges in.
	shade *= mix(1.0, 0.5, soak);
	ALBEDO = mix(shade, tint, tint_amount);
	ALPHA = seen.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = mix(0.72, 0.3, soak);
	SPECULAR = 0.35;
	// Daylight comes through a leaf.
	BACKLIGHT = shade * 0.5 * (1.0 - tint_amount);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
