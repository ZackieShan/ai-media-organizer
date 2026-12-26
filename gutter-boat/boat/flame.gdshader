shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A candle flame: a teardrop of light that is blue at the wick, white hot
// in the middle and orange at its tip, and never holds still.

uniform vec3 hot : source_color = vec3(1.0, 0.92, 0.66);
uniform vec3 tip : source_color = vec3(1.0, 0.5, 0.1);
uniform vec3 root : source_color = vec3(0.15, 0.3, 0.9);
// How bright it is drawn. 1 is white hot at its heart.
uniform float bright = 1.0;

varying float up;

void vertex() {
	// The mesh is a ball one unit across. Pull its top into a point, and let it lean and shiver.
	up = VERTEX.y + 0.5;
	float lean = sin(TIME * 13.0 + NODE_POSITION_WORLD.x * 40.0) * 0.5 + sin(TIME * 23.0 + NODE_POSITION_WORLD.z * 31.0) * 0.5;
	VERTEX.xz *= mix(1.0, 0.12, pow(up, 1.6));
	VERTEX.y += up * up * (0.55 + 0.12 * sin(TIME * 17.0));
	VERTEX.x += lean * up * up * 0.14;
}

void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.7);
	vec3 shade = mix(hot, tip, smoothstep(0.35, 1.0, up));
	shade = mix(root, shade, smoothstep(0.0, 0.22, up));
	ALBEDO = shade * (0.3 + 0.9 * rim) * bright;
}
