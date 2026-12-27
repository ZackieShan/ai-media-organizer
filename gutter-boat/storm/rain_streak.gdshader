shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.86, 0.89, 0.93, 0.3);

void fragment() {
	// Motion blur tapers at either end of a falling drop. Fade particles
	// crossing the lens before they become opaque bars in the foreground.
	float width = abs(UV.x * 2.0 - 1.0);
	float end = abs(UV.y * 2.0 - 1.0);
	float profile = (1.0 - smoothstep(0.12, 1.0, width)) * (1.0 - smoothstep(0.42, 1.0, end));
	ALBEDO = tint.rgb;
	ALPHA = tint.a * profile * smoothstep(0.12, 0.68, -VERTEX.z);
}
