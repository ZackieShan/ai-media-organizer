// The sky over the sea, and over the mall's skylights: a photograph of a real one (Poly Haven, CC0), turned so that
// its sun stands where the game's sun does.
shader_type sky;

uniform sampler2D pano : filter_linear, repeat_enable;
uniform float turn = 0.0;
uniform float gain = 1.25;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 haze = vec3(0.62, 0.70, 0.74);
uniform vec3 zenith = vec3(0.30, 0.48, 0.82);

void sky() {
	vec3 d = EYEDIR;
	float a = atan(d.x, -d.z) + turn;
	vec3 c = textureLod(pano, vec2(a / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI), 0.0).rgb;
	// a camera's exposure: the blue kept as it is, the clouds and the glare round the sun rolled off
	c = c / (1.0 + c / 2.6);
	if (!AT_CUBEMAP_PASS) c += vec3(9.0, 8.0, 6.0) * pow(max(dot(d, sun_dir), 0.0), 1200.0);
	COLOR = c * gain * 1.28;
}
