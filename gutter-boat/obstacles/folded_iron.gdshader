shader_type spatial;
render_mode cull_disabled;
// Old iron that has been driven over and rained on: rust brown, worn
// smooth and nearly bare on top, dark down in the holes.

global uniform float wetness;

uniform vec3 iron_color : source_color = vec3(0.34, 0.24, 0.17);
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 at = abs(facing.y) > 0.6 ? world.xz : vec2(world.x + world.z, world.y);
	vec3 rust = texture(grain_map, at / 0.5).rgb;
	float bright = dot(rust, vec3(0.2126, 0.7152, 0.0722));
	float top = smoothstep(0.6, 0.95, abs(facing.y));
	vec3 color = iron_color * mix(vec3(1.0), rust / max(bright, 0.02), mix(0.85, 0.16, top)) * clamp(bright / 0.12, 0.6, 1.4);
	// Feet and tyres have rubbed the high places.
	float rubbed = top * smoothstep(0.35, 0.8, texture(grain_map, at / 1.7).g * 3.0);
	color = mix(color, vec3(0.3, 0.27, 0.25), rubbed * 0.35);
	color *= mix(0.4, 1.0, top);
	ALBEDO = color * mix(1.0, 0.6, wetness);
	METALLIC = 0.35;
	ROUGHNESS = mix(0.72, 0.32, wetness * top);
	SPECULAR = 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
}
