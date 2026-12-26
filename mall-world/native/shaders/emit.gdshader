// Things that give off light: ceiling panels, neon, screens. The bake already holds what they throw on the room;
// this is only the lamp itself, bright enough to bloom and to show in the floor.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 color = vec3(1.0);
uniform float gain = 1.0;
uniform bool use_tex = false;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	vec3 c = color * gain;
	if (use_tex) c *= texture(tex, UV).rgb;
	ALBEDO = c;
}
