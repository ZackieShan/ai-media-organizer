// The two adults in the office. Unlike the shoppers they are meant to hold up to being looked at across a desk:
// their clothes are photographed cloth (Poly Haven), laid on in three directions from where each point of the body
// is at rest, so the weave stays put as they move; skin has pores, blotches and light under it; hair has strands.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, sss_mode_skin;

uniform int kind = 0;                              // 0 cloth or leather, 1 skin, 2 hair
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D fab_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D fab_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D fab_rough : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 fab_mean = vec3(0.2);                 // the cloth's own average colour; tint / fab_mean recolours it
uniform float fab_scale = 3.0;                     // repeats to the metre
uniform float bump = 1.0;
uniform float rough = 0.8;
uniform float rough_gain = 0.5;
uniform float fuzz = 0.0;                          // the soft bright edge wool has
uniform float curl = 0.0;                          // hair: 0 lies in strands, 1 is permed

varying vec3 v_rest;
varying vec3 v_rest_n;
varying vec3 v_world;

float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 0.0)), h13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(h13(i + vec3(0.0, 0.0, 1.0)), h13(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 1.0)), h13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
// the slope of a noise field, by three more taps
vec3 vgrad(vec3 p, float e) {
	float c = vnoise(p);
	return (vec3(vnoise(p + vec3(e, 0.0, 0.0)), vnoise(p + vec3(0.0, e, 0.0)), vnoise(p + vec3(0.0, 0.0, e))) - c) / e;
}

void vertex() {
	v_rest = CUSTOM0.xyz;
	v_rest_n = CUSTOM1.xyz;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base = tint.rgb;
	float r = rough;
	vec3 slope = vec3(0.0);                        // which way the surface tips, in the body's rest space (a height's gradient)
	float fade = 1.0 - smoothstep(0.0015, 0.006, length(fwidth(v_rest)));       // detail goes soft as it gets small on screen
	if (kind == 0) {
		vec3 n = normalize(v_rest_n);
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 q = v_rest * fab_scale;
		vec3 cx = texture(fab_albedo, q.zy).rgb, cy = texture(fab_albedo, q.xz).rgb, cz = texture(fab_albedo, q.xy).rgb;
		base = (cx * w.x + cy * w.y + cz * w.z) / max(fab_mean, vec3(0.004)) * tint.rgb;
		r = clamp(rough + ((texture(fab_rough, q.zy).g * w.x + texture(fab_rough, q.xz).g * w.y + texture(fab_rough, q.xy).g * w.z) - 0.5) * rough_gain, 0.05, 1.0);
		vec3 tx = texture(fab_normal, q.zy).xyz * 2.0 - 1.0, ty = texture(fab_normal, q.xz).xyz * 2.0 - 1.0, tz = texture(fab_normal, q.xy).xyz * 2.0 - 1.0;
		slope = -(vec3(0.0, tx.y, tx.x) / max(tx.z, 0.2) * w.x + vec3(ty.x, 0.0, ty.y) / max(ty.z, 0.2) * w.y + vec3(tz.x, tz.y, 0.0) / max(tz.z, 0.2) * w.z) * bump * fade;
	} else if (kind == 1) {
		// blotches the size of a hand, mottling the size of a fingernail, pores
		float blot = vnoise(v_rest * 14.0) * 0.6 + vnoise(v_rest * 37.0 + 5.0) * 0.4 - 0.5;
		float mott = vnoise(v_rest * 210.0 + 9.0) - 0.5;
		base *= vec3(1.0 + blot * 0.16, 1.0 - blot * 0.04, 1.0 - blot * 0.12) * (1.0 + mott * 0.07 * fade);
		float spots = smoothstep(0.80, 0.92, vnoise(v_rest * 95.0 + 31.0)) * fade;      // the odd age spot
		base *= mix(vec3(1.0), vec3(0.72, 0.58, 0.50), spots * 0.55);
		r = clamp(rough + blot * 0.10 + mott * 0.10, 0.2, 1.0);
		slope = (vgrad(v_rest * 900.0, 0.4) * 900.0 * 0.00005 + vgrad(v_rest * 260.0 + 3.0, 0.4) * 260.0 * 0.00022) * bump * fade;
	} else {
		// strands run down the head; a perm breaks them into curls
		vec3 q = v_rest * mix(vec3(520.0, 16.0, 520.0), vec3(150.0, 150.0, 150.0), curl);
		q += (vnoise(v_rest * 34.0) - 0.5) * mix(6.0, 0.0, curl);
		float s = vnoise(q) * 0.6 + vnoise(q * 2.3 + 11.0) * 0.4;
		float lock = vnoise(v_rest * 26.0 + 2.0);
		base *= (0.62 + 0.75 * s * fade + 0.38 * (1.0 - fade)) * (0.8 + 0.4 * lock);
		r = clamp(rough + (0.5 - s) * 0.25, 0.15, 1.0);
		vec3 gs = mix(vec3(520.0, 16.0, 520.0), vec3(150.0), curl);
		slope = vgrad(q, 0.35) * gs * mix(0.00028, 0.0011, curl) * bump * fade;
	}
	// tip the lit normal by that slope (Mikkelsen's surface gradient, carried from rest space to the posed body)
	vec3 dpx = dFdx(VERTEX), dpy = dFdy(VERTEX);
	float bhx = dot(slope, dFdx(v_rest)), bhy = dot(slope, dFdy(v_rest));
	vec3 n = normalize(NORMAL);
	vec3 r1 = cross(dpy, n), r2 = cross(n, dpx);
	float bdet = dot(dpx, r1);
	NORMAL = normalize(abs(bdet) * n - sign(bdet) * (bhx * r1 + bhy * r2));
	ALBEDO = base;
	ROUGHNESS = r;
	METALLIC = 0.0;
	SPECULAR = kind == 1 ? 0.5 : (kind == 2 ? 0.55 : 0.35);
	RIM = fuzz;
	RIM_TINT = 0.85;
	if (kind == 1) {
		SSS_STRENGTH = 0.55;
		BACKLIGHT = vec3(0.30, 0.09, 0.05);
	}
}
