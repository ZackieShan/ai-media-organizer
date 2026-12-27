shader_type spatial;
// The bed and banks of a stream: one photograph along the bottom, another
// up the banks, and a ragged line of damp earth where they meet. Vertex red
// is how far up the bank a spot is. The mesh carries the shape.

global uniform float wetness;

uniform sampler2D floor_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D floor_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D floor_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bank_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bank_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bank_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 floor_color : source_color = vec3(1.0);
uniform vec3 bank_color : source_color = vec3(1.0);
// How much ground one copy of each photograph covers, in metres.
uniform float floor_size = 0.9;
uniform float bank_size = 1.6;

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
	TANGENT = normalize(cross(NORMAL, vec3(1.0, 0.0, 0.0)));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	// Two copies of each photograph, one turned and a different size, so the repeats do not show.
	float pick = smoothstep(0.35, 0.65, noise(UV * 0.8 + 3.7));
	vec2 a = UV / floor_size;
	vec2 b = vec2(UV.y, -UV.x) / floor_size * 0.77 + 0.37;
	vec2 c = UV / bank_size;
	vec2 d = vec2(UV.y, -UV.x) / bank_size * 0.71 + 0.61;
	vec3 stones = mix(texture(floor_map, a).rgb, texture(floor_map, b).rgb, pick) * floor_color;
	vec3 earth = mix(texture(bank_map, c).rgb, texture(bank_map, d).rgb, pick) * bank_color;
	vec3 stones_arm = mix(texture(floor_arm, a).rgb, texture(floor_arm, b).rgb, pick);
	vec3 earth_arm = mix(texture(bank_arm, c).rgb, texture(bank_arm, d).rgb, pick);
	// The edge is ragged: pebbles washed up the bank, tongues of earth down it.
	float ragged = COLOR.r + (noise(UV * 5.0) - 0.5) * 0.5 + (noise(UV * 19.0 + 4.0) - 0.5) * 0.3;
	float up = smoothstep(0.42, 0.62, ragged);
	// Where they meet is bare and always damp.
	float bare = smoothstep(0.2, 0.45, ragged) * (1.0 - smoothstep(0.6, 0.9, ragged));
	vec3 color = mix(stones, earth, up);
	color = mix(color, color * vec3(0.55, 0.5, 0.44), bare * 0.75);
	color *= 0.8 + 0.4 * noise(UV * 1.7 + 11.0);
	float damp = max(wetness * mix(1.0, 0.7, up), (1.0 - smoothstep(0.3, 0.75, ragged)) * 0.75);
	ALBEDO = color * mix(1.0, 0.58, damp);
	float rough = mix(stones_arm.g, earth_arm.g, up);
	ROUGHNESS = mix(rough, mix(0.28, 0.62, up), damp);
	AO = mix(stones_arm.r, earth_arm.r, up);
	NORMAL_MAP = mix(mix(texture(floor_normal, a).rgb, texture(floor_normal, b).rgb, step(0.5, pick)), mix(texture(bank_normal, c).rgb, texture(bank_normal, d).rgb, step(0.5, pick)), up);
	NORMAL_MAP_DEPTH = 1.0;
	SPECULAR = 0.45;
}
