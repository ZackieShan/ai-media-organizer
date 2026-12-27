shader_type spatial;
// Water pouring out of a pipe or a hose into the gutter. It leaves as a flat
// tongue lying in the bottom of the pipe, arcs over, and draws in to a rope
// as it speeds up, since the same water is going by faster. Ripples run down
// it, and toward the bottom it goes white and tears. You see the street
// through it, bent. Put on a plain tube, which it bends to the path.
render_mode blend_mix, depth_draw_opaque, cull_back, shadows_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_behind : hint_screen_texture, repeat_disable, filter_linear;
// How far out it goes, how far down, and how fast it leaves, in metres and seconds.
uniform float reach = 0.2;
uniform float drop = 0.1;
uniform float speed = 1.0;
// How much water: its cross-section at the mouth in square metres, and half its width there.
uniform float section = 0.002;
uniform float half_width = 0.03;

varying float down;
varying float turn;
varying float gone;

void vertex() {
	// The tube is one across and one high. UV.y runs from its top, the mouth, to its foot.
	// (A cylinder keeps the lower half of its picture for its ends.)
	down = clamp(UV.y * 2.0, 0.0, 1.0);
	turn = UV.x;
	float air = reach / max(speed, 0.05);
	float falling = 2.0 * drop / max(air, 0.01);
	vec2 going = vec2(speed, -falling * down);
	float quick = length(going);
	gone = down * length(vec2(reach, drop));
	// The same water goes by every point, so where it is quicker it is thinner.
	float area = section * speed / quick;
	float rope = sqrt(area / PI);
	float wide = mix(half_width, rope * 1.15, smoothstep(0.0, 0.85, down));
	float thick = area / (PI * wide);
	float angle = UV.x * TAU;
	vec2 around = vec2(cos(angle), sin(angle));
	// It wobbles, more the further it has fallen.
	float ripple = textureLod(grain, vec2(turn, gone * 1.6 - TIME * quick * 0.55), 0.0).r - 0.5;
	float sway = textureLod(grain, vec2(0.3, gone * 0.7 - TIME * quick * 0.3), 0.0).r - 0.5;
	float swell = 1.0 + ripple * mix(0.35, 1.7, down);
	vec3 along = normalize(vec3(going, 0.0));
	vec3 up = vec3(-along.y, along.x, 0.0);
	vec3 middle = vec3(reach * down, -drop * down * down, sway * wide * 1.4 * down);
	// Underneath it lies on the pipe and stays flatter than on top.
	float under = around.y < 0.0 ? mix(0.6, 1.0, down) : 1.0;
	VERTEX = middle + (vec3(0.0, 0.0, 1.0) * around.x * wide + up * around.y * thick * under) * swell;
	NORMAL = normalize(vec3(0.0, 0.0, 1.0) * around.x / wide + up * around.y / thick);
	TANGENT = along;
	BINORMAL = cross(NORMAL, TANGENT);
}

void fragment() {
	float run = TIME * speed;
	// Long threads, drawn out the way the water is going, and finer ones over them.
	vec2 at = vec2(turn * 1.0, gone * 0.9 - run * 0.8);
	float threads = texture(grain, at * vec2(2.0, 1.0)).r;
	float fine = texture(grain, at * vec2(5.0, 2.6) + 0.37).r;
	float beside = texture(grain, at * vec2(2.0, 1.0) + vec2(0.02, 0.0)).r;
	float ahead = texture(grain, at * vec2(2.0, 1.0) + vec2(0.0, 0.02)).r;
	float edge = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 bumped = normalize(NORMAL + BINORMAL * (threads - beside) * 2.6 + TANGENT * (threads - ahead) * 1.6);
	NORMAL = bumped;
	float facing = clamp(dot(bumped, VIEW), 0.0, 1.0);
	vec3 behind = textureLod(screen_behind, SCREEN_UV - bumped.xy * 0.035 * (0.4 + facing), 0.0).rgb;
	// White where it is full of air: in threads at first, and nearly all of it at the foot.
	float white = smoothstep(mix(0.82, 0.36, down), mix(1.0, 0.72, down), mix(threads, fine, 0.4)) * mix(0.35, 0.8, down);
	float clear = 1.0 - white;
	ALBEDO = vec3(0.86, 0.9, 0.92) * white;
	EMISSION = behind * mix(vec3(0.74, 0.8, 0.8), vec3(0.95), facing) * clear;
	ROUGHNESS = mix(0.04, 0.6, white);
	SPECULAR = mix(0.6, 0.2, white);
	// It tears into strands before it lands, and its edges are thin.
	float torn = smoothstep(down * down * 0.72 - 0.3, down * down * 0.72 - 0.16, threads);
	ALPHA = torn * smoothstep(0.0, 0.25, edge);
}
