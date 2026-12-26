// The shape of the hall of fame's puddle, shared by the ground and the
// water so that they agree where the bottom is.

/// How far the puddle reaches from its middle, across and along, in metres.
uniform vec2 puddle_reach = vec2(0.95, 0.68);
/// How deep it is in the middle, in metres, and how far the water stands below the ground round it.
uniform float puddle_depth = 0.045;
uniform float water_below = 0.006;

float puddle_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float puddle_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(puddle_hash(cell), puddle_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(puddle_hash(cell + vec2(0.0, 1.0)), puddle_hash(cell + vec2(1.0, 1.0)), f.x), f.y
	);
}

/// Height of the ground at a place, in metres. Nought well away from the puddle.
float ground_height(vec2 at) {
	// An uneven outline, like any hollow in old asphalt.
	float angle = atan(at.y, at.x);
	float wobble = 1.0 + 0.11 * sin(angle * 3.0 + 1.3) + 0.07 * sin(angle * 5.0 + 4.0) + 0.04 * sin(angle * 9.0);
	float far = length(at / (puddle_reach * wobble));
	float bowl = 1.0 - smoothstep(0.3, 1.15, far);
	float lumps = (puddle_noise(at * 9.0) - 0.5) * 0.004 + (puddle_noise(at * 31.0) - 0.5) * 0.0012;
	return -puddle_depth * bowl + lumps * (0.4 + bowl);
}
