// How bright each part of a heap cloud is. A cloud gives off no colour of
// its own: it is as bright as the daylight reaching it.

// The cloud where the most and the least daylight reaches it.
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 belly : source_color = vec3(0.55, 0.58, 0.66);
// Which way the sun is, and how much of it there is (0 to 1).
uniform vec3 sunward = vec3(0.0, 1.0, 0.0);
uniform float sunshine = 1.0;

// [daylight] is what the model says about a spot (how high up the cloud it
// is, how open to the sky, how far out from the middle) and [facing] is
// which way the cloud's skin faces there.
vec3 cloud_colour(vec3 daylight, vec3 facing) {
	float high = smoothstep(0.0, 0.8, daylight.r);
	float light = mix(0.1, 1.0, high) * mix(0.4, 1.0, daylight.g);
	// The sunny side, and on a dull day a little more from straight above.
	float sunny = dot(facing, sunward) * 0.5 + 0.5;
	light *= mix(0.75 + 0.25 * (facing.y * 0.5 + 0.5), 0.45 + 0.75 * sunny, sunshine);
	// Under a sky that has closed over, no cloud this low gets much light at all.
	light *= mix(0.3, 1.0, sunshine);
	return mix(belly, lit, clamp(light, 0.0, 1.0));
}
