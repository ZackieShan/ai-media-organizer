// What comes up out of the toilets: a few puddles at first, then all of the floor, brown and shining, with scum on it.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform float amount = 0.0;            // 0: puddles   1: everywhere
uniform float pink = 0.0;              // the drink, swirled in
uniform vec4 walker = vec4(0.0);       // x, z of whoever is wading, how fast

global uniform float dream_time;

varying vec3 v_w;

float h2(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return n2(p) * 0.52 + n2(p * 2.03 + 7.1) * 0.28 + n2(p * 4.1 + 3.7) * 0.2; }

void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float height(vec2 p, vec2 flow) {
	float d = distance(p, walker.xy);
	float ring = sin(d * 21.0 - dream_time * 8.0) * exp(-d * 1.5) * walker.z;
	return fbm(p * 6.0 + flow * 2.0) * 0.010 + n2(p * 19.0 + flow * 3.0 + dream_time * 0.15) * 0.0022 + ring * 0.004;
}

void fragment() {
	vec2 p = v_w.xz;
	float t = dream_time;
	float wet = fbm(p * 0.55 + 3.0) - mix(0.62, -0.2, amount);
	vec2 flow = vec2(fbm(p * 1.3 + t * 0.035), fbm(p * 1.3 + 9.0 - t * 0.027));
	float m = fbm(p * 2.0 + flow * 2.2);
	float silt = n2(p * 23.0 + flow * 4.0) * 0.6 + n2(p * 61.0) * 0.4;          // it has bits in it
	vec3 c = mix(vec3(0.022, 0.012, 0.004), vec3(0.105, 0.064, 0.020), smoothstep(0.25, 0.75, m));
	c *= 0.72 + 0.56 * silt;
	// the drink, in threads, marbled through it and never quite mixing
	float vein = abs(fbm(p * 1.1 + flow * 3.4 + 4.0) - 0.5) * 2.0;
	float th = pow(1.0 - smoothstep(0.0, 0.34, vein), 1.6) * smoothstep(0.34, 0.62, fbm(p * 0.33 + 11.0));
	c = mix(c, vec3(0.40, 0.115, 0.175) * (0.75 + 0.5 * silt), pink * th * 0.85);
	// scum: a skin of small pale bubbles, thickest where the swirls have pushed it together
	float drift = fbm(p * 2.3 - flow * 2.4);
	float scum = smoothstep(0.50, 0.80, drift + (silt - 0.5) * 0.22) * mix(0.45, 0.95, amount);
	float cellv = 0.0;
	for (int k = 0; k < 2; k++) {
		float sc = k == 0 ? 34.0 : 83.0;
		vec2 bp = p * sc + flow * 3.0, bi = floor(bp), bf = fract(bp);
		float near = 9.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 q = o + vec2(h2(bi + o), h2(bi + o + 17.0)) - bf;
			near = min(near, dot(q, q));
		}
		float dome = 1.0 - smoothstep(0.0, 0.42, near);
		cellv += dome * (k == 0 ? 0.6 : 0.4);
	}
	vec3 foam = mix(vec3(0.095, 0.070, 0.030), vec3(0.225, 0.185, 0.095), cellv);
	c = mix(c, foam, scum * (0.35 + 0.65 * cellv));
	float e = 0.012, h0 = height(p, flow) + scum * cellv * 0.004;
	vec2 g = vec2(height(p + vec2(e, 0.0), flow) - height(p, flow), height(p + vec2(0.0, e), flow) - height(p, flow)) / e;
	g += (vec2(n2(p * 70.0), n2(p * 70.0 + 31.0)) - 0.5) * 0.5 * scum;
	// it stands up at its edge
	float rimk = smoothstep(0.05, 0.0, wet) * step(0.0, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(-g.x * (1.0 + rimk), 1.0, -g.y * (1.0 + rimk), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.13, 0.62, scum);
	SPECULAR = 0.34;
	ALPHA = smoothstep(0.0, 0.03, wet) * mix(0.80, 0.98, amount);
}
