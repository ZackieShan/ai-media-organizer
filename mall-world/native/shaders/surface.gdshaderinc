// Every solid thing in the dream is drawn with this. What lights a surface is chosen with a #define
// (world.gd writes the two-line shader that sets them and includes this file):
//
//   LIGHTMAPPED  walls, floors, ceilings: light baked by Cycles, fed through the engine's own lightmap path,
//                so screen-space occlusion and reflections work on it like on any other light
//   VLIGHT       props: the same bake, stored in the vertex colours (as square roots)
//   SUNLIT       with VLIGHT, out of doors: the bake holds the sky only, and the sun is added as you watch
//   neither      things that move: lit by the room's reflection probe and its lamps
//
// The lift is baked with its own lamp only, and takes the light of the room it stands in from room_light.
//
// and what it is made of with: ALBEDO_TEX, ORM_TEX, NORMAL_TEX, DETAIL (grain where Blender left a flat colour),
// MACRO (slow blotches on big textured surfaces), TRANS (thin: light comes through), WAVE (flags),
// POOL (the fountain's light), SHORE (wet sand, light under the sea), SCISSOR (cut out by the texture's alpha).

render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float lm_scale = 4.0;
uniform float spec_occ = 1.0;
uniform float rim = 0.0;
uniform vec4 detail = vec4(0.07, 0.10, 0.0005, 5.5);     // albedo, roughness, bump (m), grain (1/m)
uniform float macro = 0.0;
uniform vec3 trans = vec3(0.0);
uniform vec3 room_light = vec3(0.0);                        // the glass lift: the light of whatever room it stands in
#ifdef ALBEDO_TEX
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
#ifdef ORM_TEX
uniform sampler2D tex_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
#ifdef NORMAL_TEX
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale = 1.0;
#endif

global uniform float mirror_y;                              // the mirror camera draws nothing below the water
global uniform vec4 pool;                                   // fountain: x, z, radius, water level
global uniform vec4 shore;                                  // sea: z of the waterline, level, slope a, slope b
global uniform float dream_time;

varying vec3 v_local;
varying vec3 v_world;

float h13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h13(i), h13(i + vec3(1.0, 0.0, 0.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 0.0)), h13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(h13(i + vec3(0.0, 0.0, 1.0)), h13(i + vec3(1.0, 0.0, 1.0)), f.x), mix(h13(i + vec3(0.0, 1.0, 1.0)), h13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
float fbm3(vec3 p) { return vnoise(p) * 0.5 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.7) * 0.2; }

#if defined(POOL) || defined(SHORE)
// Light through a rippled surface bunches up where the surface curves. For a height field h the brightness on the
// floor below is 1 / |det(I - d * Hessian(h))|; h is a handful of sine waves, so the Hessian is exact.
float caustic_net(vec2 p, float t) {
	vec2 q = p + 0.35 * vec2(sin(p.y * 0.7 + t * 0.21), cos(p.x * 0.6 - t * 0.17));
	float hxx = 0.0, hxy = 0.0, hyy = 0.0;
	for (int i = 0; i < 6; i++) {
		float fi = float(i), a = fi * 2.39996 + 0.5;
		vec2 d = vec2(cos(a), sin(a));
		float s = sin(dot(d, q) * (1.6 + fi * 0.83) + t * (0.7 + 0.19 * fi) + fi * 2.1) * (0.30 / (1.0 + 0.35 * fi));
		hxx += s * d.x * d.x; hxy += s * d.x * d.y; hyy += s * d.y * d.y;
	}
	float det = (1.0 - hxx) * (1.0 - hyy) - hxy * hxy;
	return min(0.62 / max(abs(det), 0.09), 4.5);
}
#endif

void vertex() {
#ifdef WAVE
	{
		// a flag: 0 at the pole, 1 at the free edge
		float wu = UV.x, wph = VERTEX.x * 0.9;
		float a1 = wu * 7.0 - dream_time * 4.2 + wph, a2 = wu * 12.0 - dream_time * 6.1 + wph * 1.7 + UV.y * 2.0;
		float wv = sin(a1) * 0.5 + sin(a2) * 0.25;
		float dwv = cos(a1) * 0.5 * (7.0 / 1.9 + 0.9) + cos(a2) * 0.25 * (12.0 / 1.9 + 1.53);
		float slope = 0.26 * (dwv * wu + wv / 1.9);
		NORMAL = normalize(NORMAL - vec3(slope * NORMAL.z, 0.0, 0.0));      // the folds catch the light
		VERTEX.z += wv * 0.26 * wu;
		VERTEX.y -= wu * wu * 0.2 * (1.0 + 0.3 * sin(dream_time * 1.3 + wph));
		VERTEX.x -= wu * 0.07 * (1.0 - cos(wv * 2.0));
	}
#endif
	v_local = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifndef WAVE
	{
		// Thin things (chair backs, partitions, leaves) are two faces in one place, back to back, and both are drawn.
		// Slide whichever looks away a hair further along its line of sight: it stays put on the screen and always loses.
		vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		vec3 ray = VERTEX - eye;
		VERTEX += ray * (smoothstep(-0.02, 0.06, dot(NORMAL, normalize(ray))) * 0.0009);
	}
#endif
}

void fragment() {
#ifdef CLIP
	if ((CAMERA_VISIBLE_LAYERS & uint(524288)) != uint(0) && v_world.y < mirror_y) discard;
#endif
	vec4 base = albedo;
#ifdef ALBEDO_TEX
	base *= texture(tex_albedo, UV);
#endif
#ifdef SCISSOR
	ALPHA = base.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
#endif
	float rough = roughness, metal = metallic, occ = 1.0;
#ifdef ORM_TEX
	vec3 orm = texture(tex_orm, UV).rgb;
	rough *= orm.g; metal *= orm.b;
#endif
#ifdef NORMAL_TEX
	NORMAL_MAP = texture(tex_normal, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
#endif

#ifdef DETAIL
	// grain: a flat colour broken up, more where you are close enough to see it
	vec3 dp = fract(v_local / 64.0) * 64.0 * detail.w;
	float fp = length(fwidth(v_local)) * detail.w;
	float dk = 1.0 - smoothstep(0.2, 0.9, fp), dkf = 1.0 - smoothstep(0.2, 0.9, fp * 7.0), dkm = 1.0 - smoothstep(0.2, 0.9, fp * 31.0);
	float f0 = vnoise(dp * 7.0 + 3.3), m0 = vnoise(dp * 31.0 + 11.7);
	float dn = (fbm3(dp) - 0.5) * dk, df = (f0 - 0.5) * dkf, dm = (m0 - 0.5) * dkm;
	base.rgb *= 1.0 + detail.x * (dn * 1.7 + df * 0.6 + dm * 0.35);
	rough = clamp(rough + detail.y * (dn * 2.0 + df * 0.8 + dm * 0.5), 0.04, 1.0);
	if (detail.z > 0.0) {
		// the same grain as relief: its slope in the object's own space, carried onto the surface as seen
		const float be = 0.35;
		vec3 bq = dp * 7.0 + 3.3, bq2 = dp * 1.6, bq3 = dp * 31.0 + 11.7;
		float bh = vnoise(bq2);
		vec3 gf = vec3(vnoise(bq + vec3(be, 0.0, 0.0)), vnoise(bq + vec3(0.0, be, 0.0)), vnoise(bq + vec3(0.0, 0.0, be))) - f0;
		vec3 gc = vec3(vnoise(bq2 + vec3(be, 0.0, 0.0)), vnoise(bq2 + vec3(0.0, be, 0.0)), vnoise(bq2 + vec3(0.0, 0.0, be))) - bh;
		vec3 gm = vec3(vnoise(bq3 + vec3(be, 0.0, 0.0)), vnoise(bq3 + vec3(0.0, be, 0.0)), vnoise(bq3 + vec3(0.0, 0.0, be))) - m0;
		vec3 go = (gf * (7.0 * 0.35 * dkf) + gc * (1.6 * 0.65 * dk) + gm * (31.0 * 0.05 * dkm)) * (detail.w * detail.z / be);
		vec3 dpx = dFdx(VERTEX), dpy = dFdy(VERTEX);
		float bhx = dot(go, dFdx(v_local)), bhy = dot(go, dFdy(v_local));
		vec3 n = normalize(NORMAL);
		vec3 r1 = cross(dpy, n), r2 = cross(n, dpx);
		float bdet = dot(dpx, r1);
		NORMAL = normalize(abs(bdet) * n - sign(bdet) * (bhx * r1 + bhy * r2));
	}
#endif
#ifdef MACRO
	base.rgb *= 1.0 + macro * (vnoise(v_local * 0.37) + vnoise(v_local * 1.31 + 5.0) - 1.0);
#endif

	vec3 extra = room_light;               // light this surface gets that the bake does not hold, as irradiance
#ifdef POOL
	{
		// the fountain: light gathered into moving lines on the basin floor, and a faint echo of it thrown on whatever is near
		float prr = length(v_world.xz - pool.xy);
		if (pool.z > 0.0 && prr < pool.z + 6.0 && v_world.y < 6.0) {
			float cz = caustic_net((v_world.xz + v_world.y * vec2(0.31, 0.53)) * 5.5, dream_time * 0.9);
			float under = step(v_world.y, pool.w) * step(prr, pool.z);
			base.rgb *= mix(1.0, 0.42 + 0.62 * cz, under);
			extra += vec3(0.55, 0.85, 0.95) * cz * under * 0.9;
			float near_k = (1.0 - under) * smoothstep(pool.z + 6.0, pool.z - 0.5, prr) * smoothstep(6.0, 0.8, v_world.y) * smoothstep(pool.w, pool.w + 0.12, v_world.y);
			extra += vec3(0.55, 0.85, 1.0) * max(cz - 0.75, 0.0) * near_k * 0.4;
		}
	}
#endif
#ifdef SHORE
	{
		// sand the water has been on is darker and shines; under the water the light is gathered into lines and loses its red
		float wet_s = v_world.z - shore.x + 1.1 * (vnoise(vec3(v_world.x * 0.23, 0.0, dream_time * 0.03)) - 0.5);
		float wet = smoothstep(-0.9, 0.9, wet_s);
		base.rgb *= mix(vec3(1.0), vec3(0.56, 0.54, 0.52), wet);
		rough = mix(rough, 0.28, wet);
		float w_depth = shore.y - v_world.y;
		if (w_depth > 0.0) {
			float cz = caustic_net(v_world.xz * 2.1, dream_time * 0.8);
			base.rgb *= exp(-w_depth * vec3(0.9, 0.22, 0.14)) * mix(1.0, 0.4 + 0.7 * cz, smoothstep(0.0, 0.1, w_depth) * exp(-w_depth * 0.2));
		}
	}
#endif

	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ROUGHNESS = rough;
	METALLIC = metal;
#if defined(LIGHTMAPPED)
	ALBEDO = base.rgb;
	EMISSION = base.rgb * (1.0 - metal) * extra;
#elif defined(VLIGHT)
	vec3 baked = COLOR.rgb * COLOR.rgb * lm_scale + extra;
	vec3 lit = base.rgb * (1.0 - metal) * baked;
	#ifdef TRANS
	lit += base.rgb * trans * baked * 0.6;                 // the light on the far side, coming through
	#endif
	// seen edge-on, a surface picks up the light of the room behind it
	lit += pow(1.0 - ndv, 3.0) * rim * (0.3 + 0.7 * base.rgb) * baked * 0.5;
	EMISSION = lit;
	#ifdef SUNLIT
	ALBEDO = base.rgb;                                     // the sun is real: it lights this, and things shade it
	AO = 0.0;                                              // the sky's light is in the bake already
		#ifdef TRANS
	BACKLIGHT = trans;
		#endif
	#else
	ALBEDO = base.rgb * metal;                             // no lamp adds to what is baked; metals still mirror the room
	AO = clamp(dot(baked, vec3(0.3333)) * spec_occ, 0.0, 1.0);
	#endif
#else
	ALBEDO = base.rgb;
	RIM = rim;
	RIM_TINT = 0.6;
	#ifdef TRANS
	BACKLIGHT = trans;
	#endif
#endif
}
