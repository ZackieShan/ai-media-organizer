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

// Derivatives must be available on both sides of the material boundary.
// Use the rotated copy only where needed, with a consistent tangent frame.
vec3 sample_pair(sampler2D tex, vec2 at, vec2 dx, vec2 dy, float rotation, float shift, float pick) {
	vec3 first = vec3(0.0);
	if (pick < 1.0) {
		first = textureGrad(tex, at, dx, dy).rgb;
	}
	if (pick <= 0.0) {
		return first;
	}
	vec2 scale = vec2(rotation, -rotation);
	return mix(first, textureGrad(tex, at.yx * scale + shift, dx.yx * scale, dy.yx * scale).rgb, pick);
}

vec3 detail_normal(sampler2D tex, vec2 at, vec2 dx, vec2 dy, float rotation, float shift, float pick) {
	if (pick < 0.5) {
		return textureGrad(tex, at, dx, dy).rgb;
	}
	vec2 scale = vec2(rotation, -rotation);
	vec3 n = textureGrad(tex, at.yx * scale + shift, dx.yx * scale, dy.yx * scale).rgb;
	return vec3(1.0 - n.y, n.x, n.z);
}

void fragment() {
	float pick = smoothstep(0.35, 0.65, noise(UV * 0.8 + 3.7));
	float ragged = COLOR.r + (noise(UV * 5.0) - 0.5) * 0.5 + (noise(UV * 19.0 + 4.0) - 0.5) * 0.3;
	float up = smoothstep(0.42, 0.62, ragged);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec3 color = vec3(0.0);
	vec3 arm = vec3(0.0);
	vec3 normal = vec3(0.0);
	if (up < 1.0) {
		vec2 st = UV / floor_size;
		vec2 sx = dx / floor_size;
		vec2 sy = dy / floor_size;
		color = sample_pair(floor_map, st, sx, sy, 0.77, 0.37, pick) * floor_color;
		arm = sample_pair(floor_arm, st, sx, sy, 0.77, 0.37, pick);
		normal = detail_normal(floor_normal, st, sx, sy, 0.77, 0.37, pick);
	}
	if (up > 0.0) {
		vec2 st = UV / bank_size;
		vec2 sx = dx / bank_size;
		vec2 sy = dy / bank_size;
		color = mix(color, sample_pair(bank_map, st, sx, sy, 0.71, 0.61, pick) * bank_color, up);
		arm = mix(arm, sample_pair(bank_arm, st, sx, sy, 0.71, 0.61, pick), up);
		normal = mix(normal, detail_normal(bank_normal, st, sx, sy, 0.71, 0.61, pick), up);
	}
	// Where they meet is bare and always damp.
	float bare = smoothstep(0.2, 0.45, ragged) * (1.0 - smoothstep(0.6, 0.9, ragged));
	color = mix(color, color * vec3(0.55, 0.5, 0.44), bare * 0.75);
	color *= 0.8 + 0.4 * noise(UV * 1.7 + 11.0);
	float damp = max(wetness * mix(1.0, 0.7, up), (1.0 - smoothstep(0.3, 0.75, ragged)) * 0.75);
	ALBEDO = color * mix(1.0, 0.58, damp);
	float rough = arm.g;
	ROUGHNESS = mix(rough, mix(0.28, 0.62, up), damp);
	AO = arm.r;
	NORMAL_MAP = normal;
	NORMAL_MAP_DEPTH = 1.0;
	SPECULAR = 0.45;
}
