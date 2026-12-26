shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A candle flame: a teardrop of light that is blue at the wick, white hot
// in the middle and orange at its tip, and never holds still.

uniform vec3 hot : source_color = vec3(1.0, 0.92, 0.66);
uniform vec3 tip : source_color = vec3(1.0, 0.5, 0.1);
uniform vec3 root : source_color = vec3(0.15, 0.3, 0.9);
// How bright it is drawn. 1 is white hot at its heart.
uniform float bright = 1.0;
// Which way the air is carrying it, toward its own x and z. 1 lays it half over.
uniform vec2 blown = vec2(0.0);

varying float up;

void vertex() {
	// The mesh is a ball one unit across. Pull its top into a point, and let it lean and shiver.
	up = VERTEX.y + 0.5;
	float lean = sin(TIME * 13.0 + NODE_POSITION_WORLD.x * 40.0) * 0.5 + sin(TIME * 23.0 + NODE_POSITION_WORLD.z * 31.0) * 0.5;
	VERTEX.xz *= mix(1.0, 0.12, pow(up, 1.6));
	// In a wind it is laid over and shortened, and it gutters.
	float gale = min(length(blown), 1.5);
	float gutter = 0.12 + 0.2 * gale;
	VERTEX.y += up * up * (0.55 + gutter * sin(TIME * (17.0 + 14.0 * gale))) * (1.0 - 0.4 * min(gale, 1.0));
	VERTEX.x += lean * up * up * (0.14 + 0.12 * gale);
	VERTEX.xz += blown * up * up * 0.75;
}

void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.7);
	vec3 shade = mix(hot, tip, smoothstep(0.35, 1.0, up));
	shade = mix(root, shade, smoothstep(0.0, 0.22, up));
	ALBEDO = shade * (0.3 + 0.9 * rim) * bright;
}
