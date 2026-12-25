shader_type spatial;
// The fuzz on a heap cloud: soft puffs that always face the eye, set all
// over the cloud's body so that it has no hard outline. Each takes the
// brightness of the spot on the cloud it sits on.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "cloud_light.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// How solid a puff is at its middle.
uniform float thickness : hint_range(0.0, 1.0) = 0.3;

varying vec3 daylight;
varying vec3 facing;
varying vec2 turned;
varying float which;

void vertex() {
	daylight = COLOR.rgb;
	// Which way the cloud's skin faces where this puff sits.
	facing = normalize((MODEL_MATRIX * vec4(INSTANCE_CUSTOM.xyz * 2.0 - 1.0, 0.0)).xyz);
	which = fract(float(INSTANCE_ID) * 0.6180339);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Face the eye, and stand a little off the cloud toward it.
	VERTEX = centre + vec3(VERTEX.xy * size, 0.0) - normalize(centre) * size * 0.35;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float turn = which * 6.2832;
	vec2 from_middle = UV * 2.0 - 1.0;
	turned = vec2(
		from_middle.x * cos(turn) - from_middle.y * sin(turn),
		from_middle.x * sin(turn) + from_middle.y * cos(turn)
	);
}

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	float wisps = texture(grain, turned * 0.23 + vec2(which, which * 3.7)).r;
	float out_from = length(from_middle) + (wisps - 0.5) * 0.7;
	float solid = smoothstep(1.0, 0.15, out_from);
	ALBEDO = cloud_colour(daylight, normalize(facing));
	ALPHA = solid * thickness;
}
