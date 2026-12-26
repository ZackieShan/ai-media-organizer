// Old wet brickwork or poured concrete below the street. The bricks and
// the concrete are photographs (art/textures, public domain), laid on by
// where the wall is, so nothing needs unwrapping. The slime where the
// water runs, the tide line and the wet shine are worked out here.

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
/// The photograph: its colour, its bumps, and its roughness in green.
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
/// How much wall one copy of it covers, in metres, and how bright it is on the whole.
uniform float grain_size = 0.86;
uniform float grain_mean = 0.103;
uniform float grain_relief = 1.0;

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
	vec2 on_wall = own.xy;
	vec3 along = vec3(1.0, 0.0, 0.0);
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (facing.y > max(facing.x, facing.z)) {
		on_wall = own.xz;
		up = vec3(0.0, 0.0, 1.0);
	} else if (facing.x > facing.z) {
		on_wall = own.zy;
		along = vec3(0.0, 0.0, 1.0);
	}
	vec2 on_photo = on_wall / grain_size;
	vec3 photo = texture(grain_map, on_photo).rgb;
	vec3 parts = texture(grain_arm, on_photo).rgb;
	vec2 lean = (texture(grain_normal, on_photo).xy * 2.0 - 1.0) * grain_relief;
	vec3 shade;
	float height = 0.0;
	float rough = clamp(parts.g + 0.25, 0.5, 1.0);
	if (bricks > 0.5) {
		// The photograph has the bricks' own colours. Only how light they are on the whole is set here.
		shade = photo * (dot(brick_color, vec3(0.333)) / 0.105);
	} else {
		// Cast concrete keeps its colour from here and takes its marks from the photograph.
		shade = concrete_color * clamp(mix(vec3(dot(photo, vec3(0.2126, 0.7152, 0.0722))), photo, 0.5) / grain_mean, 0.2, 1.8);
	}
	shade *= mix(1.0, parts.r, 0.6);
	// Water runs down it in streaks and leaves slime, thickest low down.
	float streak = smoothstep(0.55, 0.85, noise(vec2(on_wall.x * 14.0, on_wall.y * 0.9)));
	float low = 1.0 - smoothstep(tide, tide + 0.35, own.y);
	float green = clamp(streak * 0.55 + low * 0.7, 0.0, 1.0) * (0.6 + 0.4 * noise(on_wall * 35.0));
	shade = mix(shade, slime_color, green * 0.7);
	// Dark where the water has stood.
	shade *= mix(1.0, 0.5, 1.0 - smoothstep(tide - 0.02, tide + 0.05, own.y));
	float shine = wet * (0.35 + 0.65 * streak);

	vec3 leaned = normalize(own_normal + (along * lean.x - up * lean.y) * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * leaned, 0.0)).xyz);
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
