shader_type spatial;
// The body of a heap cloud (the models are cloud_a to cloud_d). A cloud
// gives off no colour of its own: it is as bright as the daylight reaching
// each part of it. So the top is bright, the base is dark, the creases
// between billows are darker than the billows, and the side toward the sun
// is brighter than the side away. The model carries the first three of
// those in its colour (see cloud() in art/blender/build_props.py).
render_mode unshaded, cull_back, shadows_disabled;

#include "cloud_light.gdshaderinc"

global uniform float lightning;

varying vec3 world_normal;
varying vec3 daylight;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	daylight = COLOR.rgb;
}

void fragment() {
	vec3 colour = cloud_colour(daylight, normalize(world_normal));
	// Edges are thin, so more light comes through them: the silver lining.
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = mix(colour, lit, edge * mix(0.2, 0.5, sunshine)) + vec3(0.2, 0.23, 0.32) * lightning;
}
