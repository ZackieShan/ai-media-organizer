shader_type spatial;
// The far-off trees and roofs that stand round the street. A picture on a
// wall, lit by nothing, that fades out upward into the real sky.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float lightning;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
// Where the picture starts to fade and where it is gone, from 0 at its foot to 1 at its top.
uniform float fade_from = 0.42;
uniform float fade_to = 0.6;

void fragment() {
	ALBEDO = texture(picture, UV).rgb * tint * (1.0 + vec3(0.9, 1.0, 1.25) * lightning);
	ALPHA = 1.0 - smoothstep(fade_from, fade_to, 1.0 - UV.y);
}
