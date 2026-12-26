// The sky over the sea: haze at the horizon, blue overhead, and the glare around a sun you never quite look at.
shader_type sky;

uniform vec3 haze = vec3(0.62, 0.70, 0.74);
uniform vec3 zenith = vec3(0.30, 0.48, 0.82);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float gain = 1.25;

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = mix(haze, zenith, pow(h, 0.5));
	float s = max(dot(EYEDIR, sun_dir), 0.0);
	c = mix(c, vec3(3.2, 2.9, 2.3), pow(s, 30.0) * 0.9);
	if (!AT_CUBEMAP_PASS) c += vec3(9.0, 8.0, 6.0) * pow(s, 900.0);
	// below the horizon: what the sea and the sand would throw back
	c = mix(c, haze * 0.55, smoothstep(0.0, -0.25, EYEDIR.y));
	COLOR = c * gain;
}
