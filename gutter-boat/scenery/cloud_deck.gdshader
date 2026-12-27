shader_type spatial;
// The high cloud as you see it when you look up. It is drawn on a dome
// that goes wherever the camera goes, as if it were a flat layer a long
// way up, so it slides overhead and crowds toward the horizon the way a
// real layer does. What it looks like is in cloud_layer.gdshaderinc.
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;

#include "cloud_layer.gdshaderinc"

global uniform float lightning;

varying vec3 world_place;

void vertex() {
	world_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 way = normalize(world_place - CAMERA_POSITION_WORLD);
	vec4 cloud = cloud_layer(way, CAMERA_POSITION_WORLD.xz, 1.0);
	// Lightning lights the thick of the cloud from inside, less toward the horizon.
	float lit_up = lightning * smoothstep(0.0, 0.35, way.y);
	ALBEDO = cloud.rgb + vec3(0.2, 0.23, 0.33) * lit_up * (0.3 + 0.7 * cloud.a);
	ALPHA = max(cloud.a, lit_up * 0.4);
}
