shader_type spatial;
render_mode cull_disabled;

// Paper and tissue: pale and matt when dry, dark and limp where it is wet.
// It is wet wherever it is under the water, and the wet creeps on from
// there: up from the waterline, and in from the edge of a sheet lying
// flat. The edge of the wet is ragged, with a darker tide line.

uniform vec3 color : source_color = vec3(0.97, 0.95, 0.88);
// How soaked it is, from 0 to 1.
uniform float soak = 0.0;
// Height of the water it is floating in, in the world. Far below when there is none.
uniform float water_y = -1000.0;
// How far above the water the wet has climbed, in metres.
uniform float wick_height = 0.0;
// 1 for a sheet lying flat, which also soaks in from its rim.
uniform float lies_flat = 0.0;
// Half its size, for a sheet lying flat.
uniform vec3 half_size = vec3(0.03, 0.001, 0.03);
// 1 for tissue: thinner, and it wrinkles as it wets.
uniform float tissue = 0.0;
// The build bench's highlight.
uniform vec3 tint : source_color = vec3(1.0);
uniform float tint_amount = 0.0;

varying vec3 own;
varying vec3 in_world;

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 inside = fract(at);
	inside = inside * inside * (3.0 - 2.0 * inside);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), inside.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), inside.x), inside.y);
}

void vertex() {
	own = VERTEX;
	in_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 on_sheet = mix(own.xy + own.z * 0.7, own.xz, lies_flat);
	float ragged = noise(on_sheet * 420.0) * 0.6 + noise(on_sheet * 1300.0) * 0.4 - 0.5;
	// Wet under the water, and as far above it as the wet has climbed.
	float above = in_world.y - water_y;
	float climbed = wick_height * (1.0 + ragged * 0.7) + 0.0008;
	float wet = 1.0 - smoothstep(climbed - 0.0015, climbed + 0.0015, above);
	// A flat sheet soaks in from its rim to its middle.
	vec2 from_rim = (half_size.xz - abs(own.xz)) / max(min(half_size.x, half_size.z), 0.0001);
	float inward = min(from_rim.x, from_rim.y);
	float crept = soak * 1.25 + ragged * 0.22 * step(0.001, soak);
	wet = max(wet, lies_flat * (1.0 - smoothstep(crept - 0.06, crept + 0.06, inward)) * step(0.001, soak));
	// Soaked through is wet all over.
	wet = max(wet, smoothstep(0.92, 1.0, soak));
	// The tide line: darkest just behind the edge of the wet.
	float line = wet * (1.0 - wet) * 4.0;

	// Dry paper: fibres, and the odd speck.
	float fibre = noise(on_sheet * vec2(2400.0, 500.0));
	float speck = smoothstep(0.93, 0.97, noise(on_sheet * 1900.0 + 7.0));
	vec3 shade = color * (0.94 + 0.08 * fibre) * (1.0 - 0.12 * speck);
	// Wet paper is grey, darker, and lets what is behind it show.
	vec3 sodden = color * vec3(0.5, 0.5, 0.49) * (0.9 + 0.15 * fibre);
	shade = mix(shade, sodden, wet * mix(0.92, 0.75, tissue));
	shade *= 1.0 - 0.22 * line;
	shade = mix(shade, tint, tint_amount);

	// Tissue wrinkles as it wets.
	float wrinkle = noise(on_sheet * 260.0) * wet * tissue * 0.0006;
	vec3 d_across = dFdx(VERTEX);
	vec3 d_down = dFdy(VERTEX);
	vec3 first = cross(d_down, NORMAL);
	vec3 second = cross(NORMAL, d_across);
	float area = dot(d_across, first);
	NORMAL = normalize(abs(area) * NORMAL - sign(area) * (dFdx(wrinkle) * first + dFdy(wrinkle) * second));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}

	ALBEDO = shade;
	ROUGHNESS = mix(0.95, 0.32, wet);
	SPECULAR = mix(0.2, 0.55, wet);
	// Daylight comes through paper, and more through tissue.
	BACKLIGHT = shade * mix(0.25, 0.5, tissue) * (1.0 - 0.5 * wet);
}
