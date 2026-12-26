shader_type spatial;
render_mode cull_back;

// The street: asphalt, concrete and lawn. The grain of each comes from a
// photograph (art/textures, all public domain): its colour, its bumps and
// how rough it is. What is bigger than a photograph, the patches, seams,
// stains, cracks and puddles, is made here from noise so that no two
// metres of street are alike. The mesh's vertex colours say which is which
// (dark is asphalt, green is lawn, the rest is concrete) and carry the
// slab to slab shading. The global "wetness" darkens everything, makes it
// shine, and lets puddles gather on the road. The global "rain" rings
// the wet ground and the puddles where drops are landing.

global uniform float wetness;
// How hard it is raining right now, 0 to 1. Drives the rings where drops land.
global uniform float rain;

// How strongly the grain of each surface catches the light.
uniform float bump = 1.0;

group_uniforms photographs;
uniform sampler2D tar_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tar_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tar_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lawn_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
// How much ground one copy of each photograph covers, in metres.
uniform float tar_size = 1.3;
uniform float stone_size = 1.1;
uniform float lawn_size = 1.7;
// How bright each photograph is on the whole, so it can add grain without changing the colour.
uniform float tar_mean = 0.223;
uniform float stone_mean = 0.136;
uniform float lawn_mean = 0.237;
// How deep the photographed bumps are.
uniform float tar_relief = 1.1;
uniform float stone_relief = 0.8;
group_uniforms;

varying vec3 world;
varying vec3 world_normal;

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

float cloudy(vec2 at) {
	return 0.5 * noise(at) + 0.25 * noise(at * 2.1 + 7.3) + 0.15 * noise(at * 4.3 + 1.9) + 0.1 * noise(at * 8.9 + 4.1);
}

// A photograph laid over the ground without its repeats showing: two
// copies, one turned a quarter and a different size, with slow noise
// choosing between them.
vec4 untiled(sampler2D map, vec2 at, float pick) {
	return mix(texture(map, at), texture(map, vec2(at.y, -at.x) * 0.71 + 0.37), pick);
}

// The same for a map of bumps, which has to be turned with its copy.
// Gives how far the surface leans along the two directions of the ground.
vec2 untiled_lean(sampler2D map, vec2 at, float pick) {
	vec2 first = texture(map, at).xy * 2.0 - 1.0;
	vec2 second = texture(map, vec2(at.y, -at.x) * 0.71 + 0.37).xy * 2.0 - 1.0;
	// Green points up the picture, which is back along the second direction.
	vec2 lean_first = vec2(first.x, -first.y);
	vec2 lean_second = vec2(second.y, second.x);
	return mix(lean_first, lean_second, pick);
}

// Rings spreading from where raindrops land: each cell of a grid has one
// drop at a time, at its own spot and its own moment, and two grids of
// different sizes overlap so the pattern never shows.
float rain_rings(vec2 at, float time) {
	float total = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float shift = float(layer) * 17.3;
		vec2 grid = at * (9.0 + 5.0 * float(layer)) + shift;
		vec2 cell = floor(grid);
		float seed = hash(cell + shift);
		float age = fract(time * (0.8 + 0.6 * seed) + seed * 7.0);
		vec2 centre = vec2(hash(cell + 1.7 + shift), hash(cell + 9.2 + shift)) * 0.5 + 0.25;
		float away = length(fract(grid) - centre);
		float front = age * 0.42;
		total += sin((away - front) * 70.0) * smoothstep(0.07, 0.0, abs(away - front)) * (1.0 - age) * (1.0 - age);
	}
	return total;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float light = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	float lawn = smoothstep(0.08, 0.2, COLOR.g - max(COLOR.r, COLOR.b));
	float tar = (1.0 - lawn) * (1.0 - smoothstep(0.3, 0.42, light));
	float concrete = clamp(1.0 - lawn - tar, 0.0, 1.0);

	// Flat ground is mapped from above, the curb's face from the side.
	vec2 at = abs(world_normal.y) > 0.5 ? world.xz : vec2(world.x + world.z, world.y);
	// Fine grain turns to mush far away, so it fades out there.
	float near = 1.0 / (1.0 + max(-VERTEX.z - 1.5, 0.0) * 0.6);

	// Which copy of each photograph shows here.
	float pick = smoothstep(0.38, 0.62, noise(at * 0.9 + 3.7));
	float flat_ground = step(0.5, abs(world_normal.y));

	// Asphalt: black binder with pale stones in it, patched and cracked.
	// The stones are photographed. The patches and seams are not.
	vec3 tar_photo = untiled(tar_map, at / tar_size, pick).rgb;
	vec3 tar_parts = untiled(tar_arm, at / tar_size, pick).rgb;
	float tar_bright = dot(tar_photo, vec3(0.2126, 0.7152, 0.0722));
	float patches = cloudy(at * 0.9 + 11.0);
	float seam = 1.0 - smoothstep(0.0, 0.012, abs(noise(at * 2.3 + 5.0) - 0.5));
	vec3 tar_color = mix(vec3(0.03, 0.031, 0.034), vec3(0.064, 0.064, 0.066), patches);
	// The pale stones stand out of the binder more than the photograph's own range allows.
	tar_color *= mix(vec3(tar_bright), tar_photo, 0.55) / tar_mean;
	tar_color += vec3(0.11, 0.105, 0.095) * smoothstep(1.5, 2.6, tar_bright / tar_mean);
	tar_color *= mix(1.0, tar_parts.r, 0.8);
	tar_color = mix(tar_color, vec3(0.012), seam * 0.8);
	tar_color *= 0.35 + 0.65 * smoothstep(0.0, 0.35, light);
	float tar_height = -seam * 0.8;
	vec2 tar_lean = untiled_lean(tar_normal, at / tar_size, pick) * tar_relief;
	// Puddles gather in the low patches of the road when it is wet.
	float puddle = smoothstep(0.5, 0.6, cloudy(at * 1.3 + 31.0)) * smoothstep(0.25, 0.7, wetness) * step(0.5, world_normal.y);

	// Concrete: pale, cloudy, pitted, with dirty streaks. The sand and
	// the pits are photographed. The stains, cracks and grime are not.
	vec3 stone_photo = untiled(stone_map, at / stone_size, pick).rgb;
	vec3 stone_parts = untiled(stone_arm, at / stone_size, pick).rgb;
	float stone_bright = dot(stone_photo, vec3(0.2126, 0.7152, 0.0722));
	float stains = cloudy(at * vec2(1.3, 5.0) + 17.0);
	vec3 stone_color = mix(vec3(dot(paint, vec3(0.333))), paint, 0.35) * vec3(0.78, 0.77, 0.74);
	stone_color *= 0.8 + 0.3 * cloudy(at * 5.0);
	stone_color *= 1.0 - 0.3 * smoothstep(0.55, 0.8, stains);
	stone_color *= clamp(mix(vec3(stone_bright), stone_photo, 0.5) / stone_mean, 0.25, 1.9);
	// Dirt sits in the pits.
	stone_color *= mix(1.0, smoothstep(0.1, 0.75, stone_parts.r), 0.55);
	float stone_height = 0.0;
	vec2 stone_lean = untiled_lean(stone_normal, at / stone_size, pick) * stone_relief;
	// Old concrete is not one colour: warm where it has weathered, cool where it has not.
	stone_color *= mix(vec3(1.05, 1.0, 0.93), vec3(0.94, 0.98, 1.04), cloudy(at * 0.55 + 77.0));
	// Hairline cracks wander across some of the slabs, dark with dirt.
	float crack = 1.0 - smoothstep(0.0, 0.007, abs(noise(at * 1.7 + 41.0) - 0.5) + 0.004 * noise(at * 45.0));
	crack *= smoothstep(0.4, 0.62, noise(at * 0.45 + 3.0));
	stone_color = mix(stone_color, stone_color * 0.3, crack * 0.85);
	stone_height -= crack * 1.6;
	// Dirt runs down the upright faces in streaks, and gathers along their feet.
	float upright = 1.0 - step(0.5, abs(world_normal.y));
	float streaks = cloudy(vec2(at.x * 34.0, at.y * 2.2) + 53.0);
	stone_color *= 1.0 - 0.27 * upright * smoothstep(0.5, 0.82, streaks);
	// Moss and grime get a hold in the damp, in patches.
	float grime = smoothstep(0.6, 0.85, cloudy(at * 2.6 + 91.0)) * smoothstep(0.3, 0.8, noise(at * 14.0 + 2.0));
	stone_color = mix(stone_color, vec3(0.1, 0.12, 0.06), grime * 0.3);

	// Lawn: blades, mottled, with last year's leaves and thatch showing through.
	float blades = noise(at * vec2(310.0, 70.0)) * 0.6 + noise(at * vec2(90.0, 260.0) + 5.0) * 0.4;
	vec3 lawn_photo = untiled(lawn_map, at / lawn_size, pick).rgb;
	vec3 lawn_color = mix(vec3(0.035, 0.09, 0.02), vec3(0.13, 0.24, 0.05), cloudy(at * 3.0) * 0.6 + blades * 0.4);
	lawn_color = mix(lawn_color, vec3(0.2, 0.19, 0.07), smoothstep(0.75, 0.9, noise(at * 23.0)) * 0.35);
	lawn_color *= clamp(mix(vec3(dot(lawn_photo, vec3(0.333))), lawn_photo, 0.45) / lawn_mean, 0.3, 2.2);

	vec3 color = tar_color * tar + stone_color * concrete + lawn_color * lawn;
	float height = tar_height * tar * 0.0016 + stone_height * concrete * 0.0006 + blades * lawn * 0.006;
	float rough = tar * 0.92 + concrete * 0.86 + lawn * 0.75;
	rough += (tar_parts.g - 0.95) * 0.5 * tar + (stone_parts.g - 0.75) * 0.6 * concrete;

	// Wet ground is darker and shines. A puddle is a mirror.
	float soaked = wetness * (1.0 - 0.5 * lawn);
	color *= mix(1.0, 0.55, soaked * (1.0 - 0.4 * tar));
	rough = mix(rough, tar * 0.32 + concrete * 0.42 + lawn * 0.5, soaked);
	rough = mix(rough, 0.04, puddle * tar);
	height *= 1.0 - puddle * tar;
	color = mix(color, color * 0.6, puddle * tar);
	// Drops ring the puddles and, more faintly, the film of water on all the flat ground.
	float level = step(0.5, world_normal.y) * (1.0 - lawn);
	float drops = rain_rings(at, TIME) * smoothstep(0.02, 0.5, rain) * near;
	height += drops * level * (0.0009 * puddle * tar + 0.00012 * soaked);

	// The photographed grain leans the surface first. Only flat ground has
	// it: the curb's face is too small to tell. Standing water hides it.
	vec2 lean = (tar_lean * tar + stone_lean * concrete) * flat_ground * (1.0 - puddle * tar) * bump;
	lean *= 1.0 - 0.35 * soaked;
	vec3 leaned = normalize(world_normal + vec3(lean.x, 0.0, lean.y) * 0.9);
	NORMAL = normalize((VIEW_MATRIX * vec4(leaned, 0.0)).xyz);

	// Then turn the height of everything bigger into a tilt as well.
	vec3 across = dFdx(VERTEX);
	vec3 down = dFdy(VERTEX);
	float rise_across = dFdx(height) * bump;
	float rise_down = dFdy(height) * bump;
	vec3 first = cross(down, NORMAL);
	vec3 second = cross(NORMAL, across);
	float area = dot(across, first);
	NORMAL = normalize(abs(area) * NORMAL - sign(area) * (rise_across * first + rise_down * second));

	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
