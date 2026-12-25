// The high cloud: a layer far above the street, broken into white patches
// with blue between them in a sun shower, closing over and going dark and
// heavy as the storm builds. Shared by the dome it is drawn on when you
// look up (cloud_deck.gdshader) and by the sky itself (sky.gdshader), which
// is what the water and the wet road mirror.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// How much of the sky it covers, from 0 to 1.
uniform float cover : hint_range(0.0, 1.0) = 0.4;
// Its colour where it is thin and bright, and where it is thick and dark.
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 heavy : source_color = vec3(0.3, 0.32, 0.38);
// The colour of the sky at the horizon, which the layer fades into.
uniform vec3 horizon : source_color = vec3(0.8, 0.8, 0.8);
// How high the layer is, how far it has drifted, and how many metres one
// patch of cloud is across.
uniform float height = 350.0;
uniform vec2 drifted = vec2(0.0);
uniform float patch_size = 900.0;
// How thick the air is with rain, from 0 to 1. In a downpour the low sky
// is lost in it a long way up from the horizon.
uniform float haze = 0.0;

// The cloud along a line of sight from a place on the ground: its colour,
// and how much of it is there. [detail] is how much of its fine grain to
// show, from 0 to 1: a mirror as rough as a wet road cannot show any.
vec4 cloud_layer(vec3 ray, vec2 from, float detail) {
	float up = max(ray.y, 0.0001);
	vec2 over = (from + ray.xz * (height / up) + drifted) / patch_size;
	float broad = texture(grain, over).r;
	float fine = texture(grain, over * 3.7 + vec2(0.31, 0.72) - drifted * 0.0004).r;
	float billow = texture(grain, over * 11.0 + vec2(0.11, 0.53)).r;
	fine = mix(0.5, fine, detail);
	billow = mix(0.5, billow, detail);
	float thick = broad * 0.6 + fine * 0.3 + billow * 0.1;
	// More cover lowers the bar a patch of sky has to clear to hold cloud.
	float bar = mix(0.72, 0.1, cover);
	float there = smoothstep(bar - 0.05, bar + 0.22, thick);
	// Thick cloud lets less light through to its underside.
	float shade = smoothstep(bar, bar + 0.5, thick);
	vec3 colour = mix(lit, heavy, clamp(shade * (0.55 + 0.6 * cover), 0.0, 1.0));
	// Lumps in the underside catch the light.
	colour *= 0.92 + 0.16 * billow;
	// Far away it is seen edge on through a lot of air.
	float near_horizon = 1.0 - smoothstep(0.03, mix(0.3, 0.8, haze), ray.y);
	colour = mix(colour, horizon, near_horizon * 0.85);
	float amount = there * smoothstep(0.0, 0.07, ray.y) * mix(1.0, 0.55 + 0.45 * cover, near_horizon);
	return vec4(colour, amount);
}
