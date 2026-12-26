// Old wet brickwork or poured concrete below the street, laid out by where
// the wall is and not by any texture: courses of brick with mortar between,
// every brick its own shade, slime where the water runs, and a wet shine.

/// 1 for brick, 0 for cast concrete with the marks of the boards it was poured in.
uniform float bricks = 1.0;
uniform vec3 brick_color : source_color = vec3(0.2, 0.105, 0.08);
uniform vec3 mortar_color : source_color = vec3(0.2, 0.195, 0.18);
uniform vec3 concrete_color : source_color = vec3(0.3, 0.3, 0.285);
uniform vec3 slime_color : source_color = vec3(0.12, 0.17, 0.07);
/// Height of the water standing against it, in its own space: the wall is dark and green below.
uniform float tide = -100.0;
/// How wet it shines, from 0 to 1.
uniform float wet = 0.8;

varying vec3 own;
varying vec3 own_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	own = VERTEX;
	own_normal = NORMAL;
}

void fragment() {
	// Along the wall and up it, whichever way the wall faces.
	vec3 facing = abs(own_normal);
	vec2 on_wall = facing.x > facing.z ? own.zy : own.xy;
	if (facing.y > max(facing.x, facing.z)) {
		on_wall = own.xz;
	}
	vec3 shade;
	float height = 0.0;
	float rough = 0.9;
	if (bricks > 0.5) {
		// Courses 7.5 cm high, bricks 21.5 cm long, every other course shifted half a brick.
		vec2 brick_size = vec2(0.215, 0.075);
		float course = floor(on_wall.y / brick_size.y);
		vec2 in_course = vec2(on_wall.x / brick_size.x + 0.5 * mod(course, 2.0), on_wall.y / brick_size.y);
		vec2 which = floor(in_course);
		vec2 inside = fract(in_course);
		vec2 joint = vec2(0.012 / brick_size.x, 0.012 / brick_size.y);
		float is_brick = step(joint.x, inside.x) * step(joint.y, inside.y);
		float tone = hash(which);
		vec3 clay = brick_color * (0.65 + 0.7 * tone);
		clay = mix(clay, brick_color * vec3(0.55, 0.5, 0.6), step(0.86, hash(which + 9.0)));
		clay *= 0.85 + 0.3 * noise(on_wall * 180.0);
		shade = mix(mortar_color * (0.8 + 0.3 * noise(on_wall * 90.0)), clay, is_brick);
		height = is_brick * (0.002 + 0.0006 * noise(on_wall * 260.0));
		rough = mix(0.95, 0.8, is_brick);
	} else {
		// Board marks every 12 cm, pinholes, and pale streaks.
		float board = abs(fract(on_wall.y / 0.12) - 0.5);
		float seam = 1.0 - smoothstep(0.0, 0.03, board);
		float pin = smoothstep(0.8, 0.9, noise(on_wall * 140.0)) * 0.5;
		shade = concrete_color * (0.82 + 0.3 * noise(on_wall * 7.0)) * (0.92 + 0.12 * noise(on_wall * 300.0));
		shade *= 1.0 - 0.18 * seam - 0.4 * pin;
		height = -seam * 0.0008 - pin * 0.001;
	}
	// Water runs down it in streaks and leaves slime, thickest low down.
	float streak = smoothstep(0.55, 0.85, noise(vec2(on_wall.x * 14.0, on_wall.y * 0.9)));
	float low = 1.0 - smoothstep(tide, tide + 0.35, own.y);
	float green = clamp(streak * 0.55 + low * 0.7, 0.0, 1.0) * (0.6 + 0.4 * noise(on_wall * 35.0));
	shade = mix(shade, slime_color, green * 0.7);
	// Dark where the water has stood.
	shade *= mix(1.0, 0.5, 1.0 - smoothstep(tide - 0.02, tide + 0.05, own.y));
	float shine = wet * (0.35 + 0.65 * streak);

	vec3 d_across = dFdx(VERTEX);
	vec3 d_down = dFdy(VERTEX);
	vec3 first = cross(d_down, NORMAL);
	vec3 second = cross(NORMAL, d_across);
	float area = dot(d_across, first);
	NORMAL = normalize(abs(area) * NORMAL - sign(area) * (dFdx(height) * first + dFdy(height) * second));

	ALBEDO = shade;
	ROUGHNESS = mix(rough, 0.25, shine);
	SPECULAR = 0.5;
}
