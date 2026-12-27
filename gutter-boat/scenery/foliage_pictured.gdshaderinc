// What foliage_pictured and foliage_cut share.

#include "sway.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float painted = 0.0;

void vertex() {
	VERTEX = sway_vertex(MODEL_MATRIX, VERTEX);
}

void fragment() {
	vec4 sheet = texture(picture, UV);
#ifdef CUT
	if (sheet.a < 0.4) {
		discard;
	}
#endif
	vec3 seen = sheet.rgb;
	float green = smoothstep(0.02, 0.1, seen.g - max(seen.r, seen.b));
	float heart = smoothstep(0.25, 0.4, seen.g) * smoothstep(0.15, 0.35, seen.g - seen.b);
	float petal = painted * (1.0 - green) * (1.0 - heart);
	float light = max(seen.r, max(seen.g, seen.b));
	ALBEDO = mix(seen * tint, COLOR.rgb * light * 1.1, petal);
	NORMAL_MAP = texture(bumps, UV).rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	// Light comes through leaves and petals.
	BACKLIGHT = ALBEDO * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
