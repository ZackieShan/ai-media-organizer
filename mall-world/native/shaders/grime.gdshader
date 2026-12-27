// Filth. One of eight stains from a sheet (assets/art/grime.png: dark on white), multiplied onto whatever it lies on, so that
// it takes that surface's own light. Each copy says which stain it is, how bad things must be before it shows, and how strong.
shader_type spatial;
render_mode unshaded, blend_mul, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float level = 0.0;

varying flat vec4 what;

void vertex() {
	what = INSTANCE_CUSTOM;
}

void fragment() {
	float n = floor(what.x + 0.5);
	vec2 cell = vec2(mod(n, 4.0), floor(n / 4.0));
	vec3 c = texture(sheet, (cell + clamp(UV, 0.012, 0.988)) / vec2(4.0, 2.0)).rgb;
	// the pictures run off their edges: here they do not (what runs down a wall may start at the top of it)
	vec2 e = min(UV, 1.0 - UV);
	float edge = smoothstep(0.0, 0.20, e.x) * smoothstep(0.0, 0.22, n < 0.5 ? 1.0 - UV.y : e.y);
	float k = edge * what.z * smoothstep(what.y - 0.35, what.y + 0.05, level) * (1.0 - smoothstep(15.0, 27.0, length(VERTEX)));
	ALBEDO = mix(vec3(1.0), c * 1.22 + 0.035, k);          // (a little over 1 where it is thin: old damp is paler than what it dried on)
}
