// The last pass, over the finished picture: a lens that is not quite straight, colour fringes toward the corners,
// the grade for the place you are in, dark corners, film grain, and the fades.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 tint = vec3(1.0);
uniform vec3 lift = vec3(0.015, 0.018, 0.016);
uniform float sat = 0.92;
uniform float grain = 0.055;
uniform float vignette = 0.55;
uniform float ca = 0.0035;
uniform float distort = 0.045;
uniform float warp = 0.0;
uniform vec4 fade = vec4(0.0, 0.0, 0.0, 1.0);
uniform float time = 0.0;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }

vec3 to_light(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c)); }
vec3 to_screen(vec3 c) { c = clamp(c, 0.0, 1.0); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c)); }

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 c = SCREEN_UV - 0.5;
	float asp = res.x / res.y;
	vec2 cr = c * vec2(1.0, 1.0 / asp) * 1.2;
	float r2 = dot(cr, cr);
	vec2 uv = 0.5 + c * (1.0 - distort * 0.35 + distort * dot(c, c));
	uv += warp * 0.012 * vec2(sin(uv.y * 9.0 + time * 1.3), cos(uv.x * 7.0 + time * 1.1));
	vec2 fr = c * ca * (0.4 + dot(c, c) * 3.0);
	vec3 col = to_light(vec3(texture(screen_tex, uv + fr).r, texture(screen_tex, uv).g, texture(screen_tex, uv - fr).b));
	col *= tint;
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(l), col, sat);
	col = col * (1.0 - lift) + lift;
	col *= 1.0 - vignette * smoothstep(0.12, 0.62, r2);
	float g = hash(SCREEN_UV * res + fract(time * 7.31) * 173.0) + hash(SCREEN_UV * res * 0.5 + fract(time * 3.7) * 91.0) - 1.0;
	col += g * grain * (1.15 - min(l, 1.0));
	col = mix(max(col, vec3(0.0)), fade.rgb, fade.a);
	COLOR = vec4(to_screen(col), 1.0);
}
