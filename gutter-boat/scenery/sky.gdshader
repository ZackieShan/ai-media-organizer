shader_type sky;
// The sky: blue or grey above, paler at the horizon, the sun and its
// glare, and the ground's own colour below. The copy of the sky that
// things are lit by and that wet things mirror has the high cloud in it
// too, so the water in the gutter shows broken cloud sliding over. Looking
// straight at the sky, the same cloud is drawn by cloud_deck.gdshader
// instead, which can move it smoothly every frame.

#include "cloud_layer.gdshaderinc"

uniform vec3 top : source_color = vec3(0.3, 0.55, 0.9);
uniform vec3 ground : source_color = vec3(0.4, 0.4, 0.4);
// How quickly the sky pales toward the horizon.
uniform float curve = 0.2;
// How much sun there is, from 0 to 1.
uniform float sunshine = 1.0;

void sky() {
	float angle = acos(clamp(EYEDIR.y, -1.0, 1.0));
	vec3 colour;
	if (EYEDIR.y >= 0.0) {
		float rise = 1.0 - angle / (PI * 0.5);
		colour = mix(horizon, top, clamp(1.0 - pow(1.0 - rise, 1.0 / curve), 0.0, 1.0));
		if (LIGHT0_ENABLED) {
			// The sun, and the glare round it.
			float toward = dot(EYEDIR, LIGHT0_DIRECTION);
			float disc = smoothstep(0.9993, 0.9997, toward);
			float glare = pow(max(toward, 0.0), 24.0) * 0.5 + pow(max(toward, 0.0), 200.0);
			colour += LIGHT0_COLOR * sunshine * (disc * 6.0 + glare * 0.5);
		}
		if (AT_CUBEMAP_PASS) {
			vec4 cloud = cloud_layer(EYEDIR, vec2(0.0), 0.35);
			colour = mix(colour, cloud.rgb, cloud.a);
		}
	} else {
		float fall = angle / (PI * 0.5) - 1.0;
		colour = mix(horizon, ground, clamp(1.0 - pow(1.0 - fall, 50.0), 0.0, 1.0));
	}
	COLOR = colour;
}
