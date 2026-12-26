// The signs. Rows of letters that are almost letters: halves of two different ones, some mirrored, some upside down.
// Look at one for long enough and they slide apart into shapes.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;     // 8 x 4 cells: 22 letters, then 6 shapes
instance uniform vec3 tint = vec3(1.0);
instance uniform vec4 shape = vec4(1.2, 0.3, 0.0, 1.0);      // width, height (m), kind (0 shop, 1 exit, 2 small, 3 menu, 4 board), seed
instance uniform float mix_k = 0.0;                           // 0 words, 1 shapes

const vec2 GRID = vec2(8.0, 4.0);
const vec2 INNER = vec2(86.0 / 96.0, 120.0 / 128.0);          // the part of an atlas cell a glyph's box maps to

float h1(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yzx + 33.33); return fract((p.x + p.y) * p.z); }

float cell(float index, vec2 f, vec2 dx, vec2 dy) {
	vec2 c = vec2(mod(index, GRID.x), floor(index / GRID.x));
	vec2 uv = (c + 0.5 + (f - 0.5) * INNER) / GRID;
	return textureGrad(atlas, uv, dx * INNER / GRID, dy * INNER / GRID).r;
}

// one row of glyphs from x0 to x1 (in sign pixels), centred on cy: returns vec2(words, shapes)
vec2 row(vec2 px, float x0, float x1, float cy, float size, float key, vec2 ddx, vec2 ddy) {
	float step_w = size * 0.86, box_h = size * 1.2;
	float lx = (px.x - x0) / step_w;
	float i = floor(lx);
	float fy = (px.y - cy) / box_h + 0.5;
	if (lx < 0.0 || fy < 0.0 || fy > 1.0 || x0 + (i + 0.5) * step_w >= x1 - step_w * 0.3) return vec2(0.0);
	vec3 k = vec3(i, key, shape.w);
	if (h1(k) < 0.14) return vec2(0.0);                  // gaps between the words
	vec2 f = vec2(fract(lx), fy);
	vec2 dx = ddx / vec2(step_w, box_h), dy = ddy / vec2(step_w, box_h);
	float sh = cell(22.0 + floor(h1(k + 5.1) * 6.0), f, dx, dy);
	float r = h1(k + 1.7);
	vec2 g = f;
	if (r < 0.28) { g.x = 1.0 - g.x; dx.x = -dx.x; dy.x = -dy.x; }
	if (r > 0.8) { g.y = 1.0 - g.y; dx.y = -dx.y; dy.y = -dy.y; }
	float cut = 0.5 + (h1(k + 2.9) * 0.3 - 0.07) / 1.2;
	float letter = floor(h1(k + (g.y < cut ? 3.3 : 4.7)) * 22.0);
	return vec2(cell(letter, g, dx, dy), sh);
}

void fragment() {
	float kind = shape.z;
	float H = kind > 2.5 ? 192.0 : 128.0;
	float W = min(1024.0, H * shape.x / shape.y);
	vec2 px = UV * vec2(W, H);
	vec2 ddx = dFdx(px), ddy = dFdy(px);
	vec2 ink = vec2(0.0);
	vec3 bg = vec3(0.0);
	float solid = 0.0;
	if (kind > 2.5) {
		bool menu = kind < 3.5;
		bg = menu ? vec3(0.0080, 0.0065, 0.0048) : vec3(0.0015, 0.0021, 0.0030);
		solid = 1.0;
		float rows = menu ? 6.0 : 7.0, cols = menu ? 3.0 : 1.0;
		float cc = min(floor(px.x / (W / cols)), cols - 1.0), r = min(floor(px.y / (H / rows)), rows - 1.0);
		float x0 = 10.0 + cc * W / cols, x1 = (cc + 1.0) * W / cols - 14.0, cy = (r + 0.62) * H / rows;
		float size = (r < 0.5 && menu) ? 22.0 : 15.0;
		float key = cc * 17.0 + r;
		float xa = x0 + (x1 - x0) * (0.45 + h1(vec3(key, 9.0, shape.w)) * 0.3);
		ink = max(row(px, x0, xa, cy, size, key, ddx, ddy), row(px, x1 - 46.0, x1, cy, size, key + 100.0, ddx, ddy));
	} else {
		if (kind > 0.5) { bg = kind < 1.5 ? vec3(0.0030, 0.0137, 0.0052) : vec3(0.0070, 0.0056, 0.0037); solid = 1.0; }
		ink = row(px, 6.0, W - 6.0, H * 0.5, kind < 0.5 ? 86.0 : 78.0, 0.0, ddx, ddy);
	}
	float a = mix(ink.x, ink.y, mix_k);
	float gain = kind < 0.5 ? 2.6 : (kind > 2.5 && kind < 3.5 ? 1.5 : 1.8);
	ALBEDO = mix(bg, tint, a) * gain;
	ALPHA = max(solid, a);
}
