shader_type spatial;
render_mode cull_disabled;
// The leaves of the generated trees and the hedge: thousands of small
// cards, each a picture of a sprig, set all over the crown the generator
// made. Each is lit as the crown behind it is, so the tree reads as one
// round thing and not a heap of cards.

#include "sway.gdshaderinc"

uniform sampler2D sprig : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.25, 0.32, 0.12);

varying flat float own;

void vertex() {
	own = fract(dot(floor(VERTEX * 1.7), vec3(0.37, 0.61, 0.83)) + float(INSTANCE_ID % 17) * 0.13);
	VERTEX = sway_vertex(MODEL_MATRIX, VERTEX);
}

void fragment() {
	vec4 seen = texture(sprig, UV);
	// No two boughs are quite the same green.
	ALBEDO = tint * mix(vec3(0.85, 0.9, 0.8), vec3(1.2, 1.15, 0.95), own) * seen.rgb * 2.1;
	ALPHA = seen.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = ALBEDO * 0.45;
}
