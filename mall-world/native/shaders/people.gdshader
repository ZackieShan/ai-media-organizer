// The people. Skin lets a little light through and glows at the edges, cloth has a weave and a soft bright rim,
// hair is coarse. For the family at the table, something moves under the skin.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.7;
uniform vec4 detail = vec4(0.13, 0.08, 0.0010, 110.0);      // albedo, roughness, bump (m), grain (1/m)
uniform float rim = 0.4;
uniform vec3 trans = vec3(0.0);
uniform float sss = 0.0;
instance uniform float crawl = 0.0;
global uniform float dream_time;
global uniform float mirror_y;

varying vec3 v_rest;
varying vec3 v_world;

float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 0.0)), h13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(h13(i + vec3(0.0, 0.0, 1.0)), h13(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 1.0)), h13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	v_rest = CUSTOM0.xyz;              // where this point is on the body at rest: the grain stays put as they move
	if (crawl > 0.0) {
		float cw = sin(v_rest.y * 70.0 + dream_time * 2.3 + sin(v_rest.x * 50.0 - dream_time * 1.3) * 2.0) * sin(v_rest.z * 60.0 + dream_time * 1.7);
		VERTEX += NORMAL * cw * 0.007 * crawl;
	}
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & uint(524288)) != uint(0) && v_world.y < mirror_y) discard;
	vec3 base = albedo.rgb;
	vec3 dp = v_rest * detail.w;
	float fp = length(fwidth(v_rest)) * detail.w;
	float dk = 1.0 - smoothstep(0.2, 0.9, fp), dkf = 1.0 - smoothstep(0.2, 0.9, fp * 7.0);
	float f0 = vnoise(dp * 7.0 + 3.3);
	float n0 = vnoise(dp) * 0.6 + vnoise(dp * 2.03 + 7.1) * 0.4;
	float dn = (n0 - 0.5) * dk, df = (f0 - 0.5) * dkf;
	base *= 1.0 + detail.x * (dn * 1.7 + df * 0.6);
	float rough = clamp(roughness + detail.y * (dn * 2.0 + df * 0.8), 0.04, 1.0);
	if (detail.z > 0.0) {
		const float be = 0.35;
		vec3 bq = dp * 7.0 + 3.3;
		vec3 gf = vec3(vnoise(bq + vec3(be, 0.0, 0.0)), vnoise(bq + vec3(0.0, be, 0.0)), vnoise(bq + vec3(0.0, 0.0, be))) - f0;
		vec3 go = gf * (7.0 * 0.5 * dkf) * (detail.w * detail.z / be);
		vec3 dpx = dFdx(VERTEX), dpy = dFdy(VERTEX);
		float bhx = dot(go, dFdx(v_rest)), bhy = dot(go, dFdy(v_rest));
		vec3 n = normalize(NORMAL);
		vec3 r1 = cross(dpy, n), r2 = cross(n, dpx);
		float bdet = dot(dpx, r1);
		NORMAL = normalize(abs(bdet) * n - sign(bdet) * (bhx * r1 + bhy * r2));
	}
	if (crawl > 0.0) {
		float cv = sin(v_rest.y * 46.0 + dream_time * 1.1 + sin(v_rest.x * 38.0 + dream_time * 0.7) * 2.5) * sin(v_rest.x * 31.0 - dream_time * 0.9 + v_rest.z * 44.0);
		float cm = smoothstep(0.35, 0.95, cv) * crawl;
		base = mix(base, base * vec3(0.42, 0.34, 0.50), cm);
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.45;
	RIM = rim;
	RIM_TINT = 0.7;
	BACKLIGHT = trans;
	SSS_STRENGTH = sss;
}
