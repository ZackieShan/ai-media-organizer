// Far things (the hotel, the facades across the water): a picture of themselves, in the haze.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 color = vec3(1.0);
uniform bool use_tex = false;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_glow = false;
uniform sampler2D tex_glow : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float glow = 0.0;

void fragment() {
	vec3 c = color;
	if (use_tex) c *= texture(tex, UV).rgb;
	if (use_glow) c += texture(tex_glow, UV).rgb * glow;
	ALBEDO = c;
}
