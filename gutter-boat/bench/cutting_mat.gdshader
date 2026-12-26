shader_type spatial;
// A green cutting mat with a centimetre grid printed on it: a fine line
// every centimetre and a bolder one every five. Dull rubber, a little
// scuffed, and nothing like the colour of anything the kid builds with.

uniform vec3 mat_color : source_color = vec3(0.13, 0.36, 0.33);
uniform vec3 line_color : source_color = vec3(0.56, 0.78, 0.72);
/// Width and length of the mat, in metres.
uniform vec2 mat_size = vec2(0.3, 0.4);

varying vec2 on_mat;

float grid(vec2 at, float every, float thick) {
	vec2 cell = abs(fract(at / every + 0.5) - 0.5) * every;
	vec2 wide = fwidth(at) * 1.2;
	vec2 lines = 1.0 - smoothstep(vec2(thick) * 0.5, vec2(thick) * 0.5 + wide, cell);
	return max(lines.x, lines.y);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	on_mat = VERTEX.xz;
}

void fragment() {
	float is_top = step(0.5, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	// A plain border round the printed grid.
	vec2 inside = mat_size * 0.5 - abs(on_mat);
	float printed = step(0.012, min(inside.x, inside.y));
	float fine = grid(on_mat, 0.01, 0.0004) * 0.38;
	float bold = grid(on_mat, 0.05, 0.0008) * 0.8;
	float lines = max(fine, bold) * printed * is_top;
	float scuff = hash(floor(on_mat * 900.0)) * 0.035 + hash(floor(on_mat * 140.0)) * 0.03;
	ALBEDO = mix(mat_color * (0.95 + scuff), line_color, lines);
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
