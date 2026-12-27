shader_type spatial;
// Roman paving. The shape is in the mesh. This finds which stone each spot
// is on, from the same table the mesh was made with, and draws the stone,
// the dirt in the joints and the polish the wheels left.

global uniform float wetness;

// A stone to a dot: its middle along and across (in squares), its height, its shade.
uniform sampler2D stones : filter_nearest, repeat_disable;
uniform float stone_size = 0.36;
uniform float joint = 0.05;
uniform vec3 stone_color : source_color = vec3(0.4, 0.41, 0.43);
uniform vec3 dirt_color : source_color = vec3(0.2, 0.17, 0.13);
uniform vec3 moss_color : source_color = vec3(0.22, 0.28, 0.12);
uniform float rut_offset = 0.6;
uniform float rut_gauge = 1.45;
uniform float rut_width = 0.12;
uniform sampler2D grain_diff : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_nor : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x), mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), t.x), t.y);
}

void vertex() {
	// Along the street, for the grain's bumps.
	TANGENT = normalize(cross(NORMAL, vec3(1.0, 0.0, 0.0)));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec2 at = UV / stone_size + 2.0;
	ivec2 cell = ivec2(at);
	ivec2 last = textureSize(stones, 0) - 1;
	float nearest = 1e9;
	float second = 1e9;
	vec4 here = vec4(0.0);
	vec4 there = vec4(0.0);
	for (int r = -1; r <= 1; r++) {
		for (int c = -1; c <= 1; c++) {
			vec4 stone = texelFetch(stones, clamp(cell + ivec2(c, r), ivec2(0), last), 0);
			vec2 to = stone.xy - at;
			float away = dot(to, to);
			if (away < nearest) {
				second = nearest;
				there = here;
				nearest = away;
				here = stone;
			} else if (away < second) {
				second = away;
				there = stone;
			}
		}
	}
	float edge = (second - nearest) * 0.5 / max(length(here.xy - there.xy), 0.001) * stone_size;
	edge += (noise(UV * 45.0) - 0.5) * 0.012;
	float in_joint = 1.0 - smoothstep(joint * 0.22, joint * 0.62, edge);

	// Each stone is cut from a different piece of rock, so the grain starts somewhere else on each.
	vec2 grain_at = UV / 0.8 + here.w * vec2(17.3, 9.1);
	vec3 photo = texture(grain_diff, grain_at).rgb;
	float bright = dot(photo, vec3(0.2126, 0.7152, 0.0722)) / 0.132;
	vec3 color = stone_color * mix(0.72, 1.22, here.w) * mix(1.0, bright, 0.6);
	// Some of it leans warm and some cool.
	color *= mix(vec3(1.05, 1.0, 0.94), vec3(0.95, 0.99, 1.05), fract(here.w * 7.7));
	color *= 0.82 + 0.36 * noise(UV * 9.0 + here.w * 40.0);
	// The rounded edges stay dark and the crown is worn pale.
	color *= mix(0.72, 1.08, smoothstep(joint * 0.5, stone_size * 0.36, edge));
	// Wheels polish the ruts.
	float off = min(abs(UV.y - rut_offset), abs(UV.y - rut_offset - rut_gauge));
	float rut = rut_width > 0.0 ? 1.0 - smoothstep(rut_width * 0.4, rut_width * 0.9 + 0.05, off) : 0.0;
	color *= 1.0 - 0.18 * rut;

	float moss = smoothstep(0.5, 0.75, noise(UV * 1.6 + 8.0)) * (1.0 - rut);
	vec3 filth = mix(dirt_color, moss_color, moss) * (0.6 + 0.6 * noise(UV * 60.0));
	color = mix(color, filth, in_joint);

	float soaked = wetness;
	color *= mix(1.0, 0.55, soaked);
	ALBEDO = color;
	float dry_rough = mix(0.82 - 0.2 * rut, 0.95, in_joint);
	ROUGHNESS = mix(dry_rough, mix(0.24, 0.5, in_joint), soaked);
	NORMAL_MAP = texture(grain_nor, grain_at).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	AO = mix(texture(grain_arm, grain_at).r, 0.45, in_joint);
	SPECULAR = 0.5;
}
