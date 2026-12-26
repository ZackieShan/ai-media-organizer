// A doorway onto somewhere that is not behind it: the picture from a second camera standing in that other place.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

uniform sampler2D view : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = texture(view, SCREEN_UV).rgb;
}
