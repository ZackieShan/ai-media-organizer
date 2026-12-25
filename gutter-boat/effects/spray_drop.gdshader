shader_type spatial;
// One drop of water in the air, drawn out along the way it is flying: a
// round bright head and a thin tail. It has no colour of its own, only
// the daylight it catches.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

global uniform vec4 daylight : source_color;

void fragment() {
	vec2 from_middle = UV * 2.0 - 1.0;
	// The head is at the top of the streak, which leads.
	float along = UV.y;
	float width = mix(0.9, 0.2, smoothstep(0.15, 1.0, along));
	float across = abs(from_middle.x) / width;
	float body = smoothstep(1.0, 0.25, across) * smoothstep(0.0, 0.12, along) * smoothstep(1.0, 0.5, along);
	float glint = smoothstep(0.5, 0.0, across) * smoothstep(0.45, 0.1, along);
	ALBEDO = daylight.rgb * mix(0.72, 1.15, glint);
	ALPHA = body * COLOR.a * mix(0.3, 0.8, glint);
}
