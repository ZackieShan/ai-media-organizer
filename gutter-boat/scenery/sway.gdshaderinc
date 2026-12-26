// How a growing thing moves in the wind: a tree, a hedge, a tuft of
// grass, a flower. Sway.gd hands every shader that includes this the
// same wind the boats feel (storm/wind.gd): the wind that blows all the
// time, and the gust front crossing the street, so the far trees bend
// before the near ones and you can see a gust coming.
//
// The whole plant leans downwind by the push of the air, which grows
// with the square of its speed, and more the higher up it is, the way a
// springy stem bends. It rocks about that lean at its own pace. On top
// of that each leaf shivers, faster the harder it blows.

/// The wind that blows all the time, at head height, in metres a second.
uniform vec3 sway_steady = vec3(0.0);
/// The gust passing now: its wind at the peak, where its middle is and how long it is from front to back.
uniform vec3 sway_peak = vec3(0.0);
uniform vec3 sway_front = vec3(0.0);
uniform float sway_spread = 1.0;
/// Seconds, and how far the shiver of the leaves has run on (it runs faster in more wind).
uniform float sway_clock = 0.0;
uniform float sway_beat = 0.0;
/// How far the top leans in a wind of 5 m/s, in metres, and how tall the plant is as modelled.
uniform float sway_lean = 0.0;
uniform float sway_height = 1.0;
/// How many times a second it rocks.
uniform float sway_rate = 1.0;
/// How far a leaf shivers for each metre a second of wind, in metres.
uniform float sway_shiver = 0.0;
/// 0 for a plant that moves as one (a tree). 1 for a long thing that the wind runs along (a hedge).
uniform float sway_wide = 0.0;

// The wind at head height over a spot in the world.
vec3 sway_wind(vec3 spot) {
	vec3 blowing = sway_steady;
	float peak = length(sway_peak);
	if (peak > 0.001) {
		float behind = dot(spot - sway_front, sway_peak / peak) / max(sway_spread, 0.01);
		blowing += sway_peak * exp(-0.5 * behind * behind);
	}
	return blowing;
}

// How far the wind moves a point of a plant, in the world. `root` is
// where the plant stands, `spot` where the point is, `height` how far up
// the plant it is, as modelled.
vec3 sway_move(vec3 root, vec3 spot, float height) {
	root = mix(root, vec3(spot.x, root.y, spot.z), sway_wide);
	vec3 wind = sway_wind(root);
	wind.y = 0.0;
	float speed = length(wind);
	float up = clamp(height / max(sway_height, 0.001), 0.0, 1.6);
	// Each plant keeps its own time.
	float own = dot(root.xz, vec2(1.71, 2.37)) * mix(1.0, 0.25, sway_wide);
	float turn = sway_clock * 6.2832 * sway_rate;
	float rock = 1.0 + 0.4 * sin(turn + own) + 0.2 * sin(turn * 2.3 + own * 1.7);
	vec3 lean = wind * speed * (sway_lean / 25.0) * up * up * rock;
	// It rocks a little across the wind as well.
	lean += vec3(-wind.z, 0.0, wind.x) * speed * (sway_lean / 25.0) * up * up * 0.25 * sin(turn * 0.7 + own * 2.9);
	// The shiver: each bit of it on its own.
	float bit = dot(spot, vec3(37.1, 51.7, 43.3));
	vec3 shiver = vec3(
		sin(sway_beat * 6.2832 + bit), sin(sway_beat * 5.1 + bit * 1.3) * 0.6, sin(sway_beat * 7.3 + bit * 0.7)
	) * sway_shiver * speed * up;
	return lean + shiver;
}

// Moves VERTEX, given in the model's own space, by the wind.
vec3 sway_vertex(mat4 model, vec3 vertex) {
	vec3 root = model[3].xyz;
	vec3 spot = (model * vec4(vertex, 1.0)).xyz;
	vec3 moved = sway_move(root, spot, vertex.y);
	// Back into the model's own space: it may be turned and scaled.
	float size = dot(model[0].xyz, model[0].xyz);
	return vertex + (transpose(mat3(model)) * moved) / max(size, 0.000001);
}
