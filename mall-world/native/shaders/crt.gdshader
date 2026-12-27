// A picture on a bank of old black-and-white monitors: curved glass, scan lines, a roll bar, and the glass's own shine.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear, repeat_disable;
uniform float use_tex = 0.0;
uniform float gain = 1.0;
uniform float seed = 0.0;
uniform vec3 phosphor : source_color = vec3(0.80, 0.93, 1.0);

global uniform float dream_time;

float h1(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	c *= 1.0 + 0.055 * dot(c, c);
	vec2 uv = c * 0.5 + 0.5;
	float in_glass = smoothstep(1.0, 0.97, max(abs(c.x), abs(c.y)));
	float t = dream_time;
	float line = floor(uv.y * 240.0);
	uv.x += (h1(vec2(line, floor(t * 24.0) + seed)) - 0.5) * 0.0022 + sin(uv.y * 5.0 + t * 0.7 + seed) * 0.0012;
	vec3 p = use_tex > 0.5 ? texture(tex, uv).rgb : vec3(0.0);
	float v = dot(p, vec3(0.3, 0.59, 0.11));
	v = pow(clamp(v, 0.0, 1.0), 0.85) * 1.15 + 0.025;
	float snow = h1(floor(uv * vec2(320.0, 240.0)) + floor(t * 30.0) * 1.7 + seed);
	v = mix(v + (snow - 0.5) * 0.05, snow * 0.5, 1.0 - use_tex);
	v *= 0.80 + 0.20 * sin(uv.y * 240.0 * 6.28318);
	float bar = fract(uv.y + t * 0.11 + seed);
	v *= 1.0 + 0.10 * smoothstep(0.0, 0.1, bar) * smoothstep(0.24, 0.1, bar);
	v *= (1.0 - 0.35 * dot(c * 0.72, c * 0.72)) * (0.97 + 0.03 * sin(t * 61.0 + seed));
	ALBEDO = phosphor * max(v, 0.0) * gain * in_glass + vec3(0.0012);
}
