// Glass: nothing of its own, only what it mirrors, laid over what is behind it.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform float strength = 1.0;

void fragment() {
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 0.5 * strength;
}
