shader_type spatial;
// The high cloud as you see it when you look up. It is drawn on a dome
// that goes wherever the camera goes, as if it were a flat layer a long
// way up, so it slides overhead and crowds toward the horizon the way a
// real layer does. What it looks like is in cloud_layer.gdshaderinc.
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled, fog_disabled;

#include "cloud_layer.gdshaderinc"

varying vec3 world_place;

void vertex() {
	world_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 cloud = cloud_layer(normalize(world_place - CAMERA_POSITION_WORLD), CAMERA_POSITION_WORLD.xz, 1.0);
	ALBEDO = cloud.rgb;
	ALPHA = cloud.a;
}
