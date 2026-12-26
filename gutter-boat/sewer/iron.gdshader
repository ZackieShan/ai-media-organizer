shader_type spatial;
// Cast iron left out in the rain for forty years: nearly black, a little
// brown where it has rusted, cast with a pebbled skin, wet on top. The
// rust and the pitted skin are a photograph (art/textures, public domain).

uniform vec3 iron_color : source_color = vec3(0.09, 0.085, 0.085);
uniform vec3 rust_color : source_color = vec3(0.3, 0.14, 0.06);
/// How much of it has rusted, from 0 to 1.
uniform float rust = 0.22;
/// 1 raises a pattern of studs on faces that look up, as on a lid you walk on.
uniform float studs = 0.0;
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
/// How much iron one copy of the photograph covers, in metres.
uniform float grain_size = 0.5;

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
	vec3 facing = abs(own_normal);
	vec2 on_face = facing.y > 0.6 ? own.xz : (facing.x > facing.z ? own.zy : own.xy);
	vec3 photo = texture(grain_map, on_face / grain_size).rgb;
	vec2 lean = texture(grain_normal, on_face / grain_size).xy * 2.0 - 1.0;
	// The photograph is rust all over. Noise says where it has broken through the black.
	float patch = noise(on_face * 60.0) * 0.5 + noise(on_face * 190.0) * 0.5;
	float rusty = smoothstep(1.0 - rust, 1.0 - rust + 0.25, patch * 0.7 + dot(photo, vec3(2.2)) * 0.3);
	float height = 0.0;
	if (studs > 0.5 && facing.y > 0.6) {
		vec2 cell = fract(on_face / 0.028) - 0.5;
		height += (1.0 - smoothstep(0.18, 0.3, length(cell))) * 0.0016;
	}
	vec3 along = facing.y > 0.6 ? vec3(1.0, 0.0, 0.0) : (facing.x > facing.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 up = facing.y > 0.6 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 leaned = normalize(own_normal + (along * lean.x - up * lean.y) * 0.7);
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * leaned, 0.0)).xyz);
	vec3 d_across = dFdx(VERTEX);
	vec3 d_down = dFdy(VERTEX);
	vec3 first = cross(d_down, NORMAL);
	vec3 second = cross(NORMAL, d_across);
	float area = dot(d_across, first);
	NORMAL = normalize(abs(area) * NORMAL - sign(area) * (dFdx(height) * first + dFdy(height) * second));
	ALBEDO = mix(iron_color * (0.7 + 0.6 * dot(photo, vec3(2.0))), rust_color * photo / 0.06, rusty * 0.6);
	METALLIC = mix(0.7, 0.1, rusty);
	ROUGHNESS = mix(0.42, 0.9, rusty);
}
