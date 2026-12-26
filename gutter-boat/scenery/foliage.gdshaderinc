// Leaves, hedges, grass and flowers as they were painted in Blender,
// moving in the wind (see sway.gdshaderinc). It shows what the plain
// material it replaces showed: one colour, or the colours painted on the
// model's corners, and how rough it is.

uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
/// 1 if the colours painted on the model's corners are the surface's colour.
uniform float painted = 0.0;
/// 1 if those colours are stored the way a screen stores them and have to be turned into amounts of light.
uniform float painted_for_screen = 0.0;

#include "sway.gdshaderinc"

void vertex() {
	VERTEX = sway_vertex(MODEL_MATRIX, VERTEX);
	if (painted_for_screen > 0.5) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
}

void fragment() {
	ALBEDO = tint * mix(vec3(1.0), COLOR.rgb, painted);
	ROUGHNESS = roughness;
}
