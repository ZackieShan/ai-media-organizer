// The wave behind the mall. The sun is behind it too: its face is in its own shadow, lit by the sky,
// and where the water thins toward the lip the light comes through it.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(7.0, 6.3, 5.18);
uniform vec3 sky_amb = vec3(2.036, 2.375, 2.827);

varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world), N = normalize(v_normal);
	if (dot(N, V) < 0.0) N = -N;
	vec3 t = texture(tex, UV).rgb;
	float F = 0.02 + 0.98 * pow(1.0 - max(dot(N, V), 0.0), 5.0);
	vec3 col = t * sky_amb * 0.36;
	col = mix(col, sky_amb * 0.62, F * 0.55);                           // the sky in its face
	float thin = smoothstep(0.30, 0.97, 1.0 - UV.y);                    // v runs down: 0 is the lip
	float fwd = pow(max(dot(-V, sun_dir), 0.0), 2.0);
	col += sun_color * mix(vec3(0.05, 0.30, 0.27), vec3(0.40, 0.72, 0.58), thin) * thin * thin * (0.10 + 0.55 * fwd) * (0.6 + 0.4 * t.g / max(t.b, 0.05));
	ALBEDO = col;
}
