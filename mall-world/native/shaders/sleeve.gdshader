// What goes past the glass of the lift: storeys, then the same storeys sideways.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform float drop = 0.0;
uniform float side = 0.0;
uniform vec2 blur = vec2(0.0);
uniform float glow = 1.0;
uniform float side_amt = 0.0;

varying vec3 v_w;
varying vec3 v_n;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec3 storey(vec2 p) {
	float fy = p.y / 3.8, fl = fract(fy), id = floor(fy);
	float cx = p.x / 5.2, cl = fract(cx), cid = floor(cx);
	float h = hash(vec2(cid, id));
	vec3 c = vec3(0.010, 0.011, 0.012);
	float open = step(0.13, fl) * step(fl, 0.87) * step(0.05, cl) * step(cl, 0.95);
	float lit = step(0.3, h);
	vec3 room = mix(vec3(0.03, 0.028, 0.026), vec3(0.42, 0.36, 0.27), smoothstep(0.5, 0.87, fl)) * (0.12 + 0.88 * lit);
	room *= 0.6 + 0.8 * vec3(hash(vec2(id, cid)), hash(vec2(cid + 3.0, id)), hash(vec2(id + 7.0, cid + 1.0)));
	float lamp = step(0.80, fl) * step(fl, 0.835) * step(0.15, fract(cx * 3.0)) * step(fract(cx * 3.0), 0.7);
	float gate = step(0.5, fract(p.x * 9.0)) * step(0.5, hash(vec2(cid + 11.0, id))) * 0.5;
	c = mix(c, room * (1.0 - gate), open);
	c += vec3(2.4, 2.2, 1.7) * lamp * open * lit;
	return c;
}

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 p = abs(v_n.x) > 0.5 ? vec2(v_w.z + side, v_w.y + drop) : vec2(v_w.x, v_w.y + drop);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 9; i++) {
		float k = (float(i) + 0.5) / 9.0 - 0.5;
		c += storey(p + blur * k);
	}
	c /= 9.0;
	if (abs(v_n.x) < 0.5) c *= 1.0 - 0.9 * side_amt;
	ALBEDO = c * glow;
}
