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
	vec3 c = mix(vec3(0.030, 0.017, 0.006), vec3(0.150, 0.098, 0.030), smoothstep(0.32, 0.68, m));
	c = mix(c, vec3(0.62, 0.14, 0.30), pink * smoothstep(0.50, 0.64, fbm(p * 0.8 + flow * 2.6 + 4.0)));
	// scum: pale, matt, gathered at the edges of the swirls; and bubbles in it
	float scum = smoothstep(0.60, 0.70, fbm(p * 3.4 - flow * 1.6)) * mix(0.35, 0.8, amount);
	c = mix(c, vec3(0.34, 0.29, 0.15), scum);
	vec2 bp = p * 26.0 + flow * 3.0, bi = floor(bp), bf = fract(bp) - 0.5;
	float br = 0.12 + 0.3 * h2(bi + 5.0), bd = length(bf - (vec2(h2(bi), h2(bi + 9.0)) - 0.5) * 0.3);
	float bub = step(0.72, h2(bi + 2.0)) * scum * smoothstep(0.06, 0.0, abs(bd - br));
	c += bub * vec3(0.22, 0.19, 0.11);
	float e = 0.012, h0 = height(p, flow);
	vec2 g = vec2(height(p + vec2(e, 0.0), flow) - h0, height(p + vec2(0.0, e), flow) - h0) / e;
	// it stands up at its edge
	float rimk = smoothstep(0.05, 0.0, wet) * step(0.0, wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(-g.x * (1.0 + rimk), 1.0, -g.y * (1.0 + rimk), 0.0)).xyz);
	ALBEDO = c;
	ROUGHNESS = mix(0.07, 0.55, scum);
	SPECULAR = 0.6;
	ALPHA = smoothstep(0.0, 0.025, wet) * mix(0.80, 0.97, amount);
}
