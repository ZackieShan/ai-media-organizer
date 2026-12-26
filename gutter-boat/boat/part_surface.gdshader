shader_type spatial;
render_mode cull_disabled;

// What boat parts are made of: bark, bare wood, cork, plastic, a leaf, a
// match head. All from noise laid along the part, so there are no
// texture files. Parts lie along Z, or stand along Y for a mast.

// 0 bark, 1 bare wood, 2 cork, 3 plastic, 4 leaf, 5 match head, 6 sugar,
// 7 sponge, 8 crinkled foil, 9 wax, 10 soap, 11 smooth metal
uniform int stuff = 1;
uniform vec3 color : source_color = vec3(0.8, 0.7, 0.5);
// How soaked it is, from 0 to 1: darker and shinier.
uniform float soak = 0.0;
// The build bench's highlight.
uniform vec3 tint : source_color = vec3(1.0);
uniform float tint_amount = 0.0;
// Which way the grain runs: 0 along Z, 1 along Y.
uniform float upright = 0.0;

varying vec3 own;
varying vec3 own_normal;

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
	own_normal = NORMAL;
}

void fragment() {
	// Along the grain, and round or across it.
	float along = mix(own.z, own.y, upright);
	vec2 across = mix(own.xy, own.xz, upright);
	float round_it = atan(across.y, across.x);
	vec3 shade = color;
	float height = 0.0;
	float rough = 0.7;
	float sheen = 0.5;
	float metal = 0.0;
	if (stuff == 0) {
		// Bark: long furrows, flecks, the odd pale scar.
		float furrow = noise(vec2(round_it * 5.0, along * 55.0));
		float fine = noise(vec2(round_it * 17.0, along * 420.0));
		float fleck = smoothstep(0.82, 0.92, noise(vec2(round_it * 9.0, along * 900.0)));
		shade = color * (0.45 + 0.75 * furrow) * (0.85 + 0.3 * fine);
		shade = mix(shade, color * 1.9, fleck * 0.5);
		height = furrow * 0.0006 + fine * 0.00015;
		rough = 0.85;
	} else if (stuff == 1) {
		// Bare wood: fine straight grain.
		float grain = noise(vec2(across.x * 2600.0 + round_it * 3.0, along * 26.0));
		float figure = noise(vec2(across.x * 300.0, along * 6.0));
		shade = color * (0.86 + 0.16 * grain) * (0.92 + 0.12 * figure);
		height = grain * 0.00004;
		rough = 0.62;
	} else if (stuff == 2) {
		// Cork: mottled, with dark pits.
		float mottle = noise(vec2(round_it * 6.0, along * 240.0));
		float pit = smoothstep(0.72, 0.86, noise(vec2(round_it * 14.0 + 3.0, along * 620.0)));
		shade = color * (0.8 + 0.3 * mottle) * (1.0 - 0.6 * pit);
		height = mottle * 0.0002 - pit * 0.0004;
		rough = 0.9;
	} else if (stuff == 3) {
		// Plastic: one colour, glossy, with a knurled side to grip.
		float side = 1.0 - abs(own_normal.y);
		height = side * 0.00025 * sin(round_it * 60.0);
		shade = color * (0.92 + 0.08 * noise(own.xz * 900.0));
		rough = 0.28;
	} else if (stuff == 4) {
		// A leaf: a midrib, side veins, blotches where it has started to turn.
		float rib = 1.0 - smoothstep(0.0, 0.0012, abs(own.x));
		float veins = 1.0 - smoothstep(0.0, 0.25, abs(fract((own.y * 1.0 - abs(own.x) * 0.9) * 150.0) - 0.5));
		float blotch = noise(own.xy * 260.0);
		shade = mix(color, color * vec3(0.6, 0.42, 0.3), smoothstep(0.45, 0.8, blotch));
		shade = mix(shade, color * vec3(1.25, 1.15, 0.7), smoothstep(0.7, 0.9, noise(own.xy * 90.0 + 4.0)) * 0.5);
		shade *= 1.0 - 0.3 * veins * 0.5 - 0.4 * rib;
		height = -(rib * 0.0002 + veins * 0.00005);
		rough = 0.55;
		// Daylight comes through a leaf.
		BACKLIGHT = shade * 0.5;
	} else if (stuff == 5) {
		// A match head: matt and gritty.
		shade = color * (0.85 + 0.3 * noise(own.xz * 4000.0 + own.y * 3000.0));
		rough = 0.95;
	} else if (stuff == 6) {
		// Sugar: white grains that catch the light.
		float grain = noise(own.xz * 3600.0 + own.y * 2900.0);
		float glint = smoothstep(0.8, 0.95, noise(own.xy * 5200.0 + own.z * 4100.0));
		shade = color * (0.86 + 0.16 * grain);
		height = grain * 0.00012;
		rough = mix(0.85, 0.2, glint);
		sheen = 0.5 + glint * 0.4;
	} else if (stuff == 7) {
		// A sponge: full of holes, big and small.
		float holes = smoothstep(0.55, 0.75, noise(own.xz * 700.0 + own.y * 500.0));
		float fine = smoothstep(0.5, 0.8, noise(own.xy * 1900.0 + own.z * 1700.0));
		float pitted = max(holes, fine * 0.6);
		shade = color * (1.0 - 0.55 * pitted);
		height = -pitted * 0.0005;
		rough = 0.95;
	} else if (stuff == 8) {
		// Kitchen foil: bright metal, creased every which way.
		vec2 crease = floor(own.xz * 420.0 + noise(own.xz * 300.0) * 2.0);
		float facet = hash(crease) + noise(vec2(round_it * 9.0, own.y * 900.0)) * 0.6;
		shade = color * (0.85 + 0.2 * facet);
		height = facet * 0.0005;
		rough = 0.22 + 0.15 * hash(crease + 5.0);
		metal = 1.0;
	} else if (stuff == 9) {
		// Wax or lacquer: one strong colour with a soft shine.
		float drag = noise(vec2(round_it * 4.0, along * 300.0));
		shade = color * (0.92 + 0.1 * drag);
		height = drag * 0.00003;
		rough = 0.42;
	} else if (stuff == 10) {
		// Soap: smooth, pale, a little see-through at the edges.
		float streak = noise(vec2(across.x * 500.0, along * 60.0));
		shade = color * (0.95 + 0.07 * streak);
		rough = 0.3;
		sheen = 0.6;
	} else {
		// Smooth metal, spun: fine rings round its middle.
		float rings = noise(vec2(length(own.xz) * 2600.0, 0.5));
		shade = color * (0.9 + 0.12 * rings);
		rough = 0.3;
		metal = 1.0;
	}

	// Wet wood is darker and shines.
	float takes_water = (stuff == 3 || stuff >= 8) ? 0.0 : 1.0;
	shade *= mix(1.0, 0.5, soak * takes_water);
	rough = mix(rough, 0.3, soak * takes_water);
	shade = mix(shade, tint, tint_amount);

	vec3 d_across = dFdx(VERTEX);
	vec3 d_down = dFdy(VERTEX);
	vec3 first = cross(d_down, NORMAL);
	vec3 second = cross(NORMAL, d_across);
	float area = dot(d_across, first);
	NORMAL = normalize(abs(area) * NORMAL - sign(area) * (dFdx(height) * first + dFdy(height) * second));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}

	ALBEDO = shade;
	ROUGHNESS = rough;
	SPECULAR = sheen;
	METALLIC = metal;
}
