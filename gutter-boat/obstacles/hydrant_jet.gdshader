shader_type spatial;
// The jet from an open hydrant. The mesh is a plain tube; this bends it
// along the path the water really takes (out at the speed it leaves the
// nozzle, down as anything falls), fattens it and flattens it into a fan
// as it goes, and breaks it up into ropes and holes toward the end, where
// a real jet has torn itself apart into spray.
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled;

global uniform vec4 daylight : source_color;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// How far out the jet lands and how far it falls on the way, in metres.
uniform float reach = 1.0;
uniform float drop = 0.5;
// How fast the water is moving along it.
uniform float speed = 4.0;
// Half its width at the nozzle, and at the far end across and up-and-down.
uniform float nozzle = 0.03;
uniform float fan_wide = 0.12;
uniform float fan_thick = 0.05;
// How hard it is running, from 0 to 1.
uniform float gush = 1.0;

varying float along;
varying float around;

void vertex() {
	along = VERTEX.y + 0.5;
	around = atan(VERTEX.z, VERTEX.x) / 6.2832 + 0.5;
	vec2 ring = vec2(VERTEX.x, VERTEX.z);
	// It shivers, more the farther it has gone.
	float shiver = (texture(grain, vec2(along * 0.4 - TIME * 0.9, 0.3)).r - 0.5) * 0.05 * along;
	vec3 path = vec3(reach * along, -drop * along * along + shiver, shiver * 0.6);
	vec3 heading = normalize(vec3(reach, -2.0 * drop * along, 0.0));
	vec3 sideways = vec3(0.0, 0.0, 1.0);
	vec3 upward = cross(sideways, heading);
	float spread = pow(along, 1.4);
	vec3 out_from = sideways * ring.x * mix(nozzle, fan_wide, spread) + upward * ring.y * mix(nozzle, fan_thick, spread);
	VERTEX = path + out_from;
	NORMAL = normalize(sideways * ring.x + upward * ring.y);
}

void fragment() {
	// Ropes of water sliding down the jet at the speed the water is going.
	float slide = TIME * speed / max(reach, 0.2);
	float ropes = texture(grain, vec2(around * 2.0, along * 0.5 - slide * 0.5)).r;
	float torn = texture(grain, vec2(around * 3.0 + 0.37, along * 1.3 - slide * 1.1)).r;
	// Solid at the nozzle, more hole than water by the end.
	float breakup = smoothstep(0.15, 1.0, along);
	float solid = smoothstep(breakup * 0.75 - 0.15, breakup * 0.75 + 0.2, torn + 0.15);
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	// Clear and glassy at the nozzle, white where it has taken in air.
	vec3 glass = vec3(0.62, 0.74, 0.8);
	vec3 white = vec3(1.0);
	float aired = clamp(breakup * 0.8 + ropes * 0.5 + edge * 0.3, 0.0, 1.0);
	ALBEDO = daylight.rgb * mix(glass, white, aired);
	ALPHA = solid * mix(0.8, 0.55, breakup) * smoothstep(1.0, 0.85, along) * gush;
}
