shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// A plastic drinks bottle: thin clear plastic you see through, with a
// painted cap, and what is left of its paper label.

uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 plastic : source_color = vec3(0.6, 0.8, 0.9);
uniform vec3 cap : source_color = vec3(0.9);
uniform vec3 label : source_color = vec3(0.9);
// How far up the model the cap starts, and where the label is.
uniform float cap_from = 0.09;
uniform vec2 label_at = vec2(-0.02, 0.03);

varying vec3 own;

void vertex() {
	own = VERTEX;
}

void fragment() {
	NORMAL_MAP = texture(bumps, UV).rgb;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float is_cap = step(cap_from, own.y);
	// The label has a torn edge.
	float torn = 0.0025 * sin(atan(own.z, own.x) * 5.0) + 0.0015 * sin(atan(own.z, own.x) * 13.0 + 1.0);
	float is_label = step(label_at.x, own.y) * step(own.y, label_at.y + torn);
	float solid = max(is_cap, is_label);
	ALBEDO = mix(plastic, mix(label, cap, is_cap), solid);
	// Clear face on, and thicker looking where it turns away from you.
	ALPHA = mix(mix(0.16, 0.62, edge * edge), 1.0, solid);
	ROUGHNESS = mix(0.06, 0.5, solid);
	SPECULAR = mix(0.8, 0.4, solid);
}
