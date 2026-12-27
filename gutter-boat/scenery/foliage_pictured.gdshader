shader_type spatial;
render_mode cull_disabled;
// A growing thing whose look comes from its picture: the generated trees,
// the hedge and the flowers. It moves in the wind like the rest. A flower's
// petals take the colour each flower was given: whatever in the picture is
// neither green nor a yellow heart.

#include "sway.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float painted = 0.0;

void vertex() {
	VERTEX = sway_vertex(MODEL_MATRIX, VERTEX);
}

void fragment() {
	vec3 seen = texture(picture, UV).rgb;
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
