shader_type spatial;
// A generated car is one piece with one picture, and its body is white in
// it. This paints the bodywork only, and makes the hubcaps and bumpers
// bright metal. Glass, rubber, trim and lamps stay as the picture has them.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
uniform sampler2D rough_metal : hint_default_white, filter_linear_mipmap;
// Red is paintwork, green is bright metal, blue is tyre rubber.
uniform sampler2D parts : hint_default_black, filter_linear_mipmap;
uniform vec3 paint : source_color = vec3(0.7, 0.1, 0.1);
uniform float paint_gloss : hint_range(0.0, 1.0) = 0.78;
uniform vec3 metal_color : source_color = vec3(0.86, 0.87, 0.88);
uniform float metal_roughness : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	vec3 seen = texture(picture, UV).rgb;
	vec3 part = texture(parts, UV).rgb;
	vec3 orm = texture(rough_metal, UV).rgb;
	// The white body carries the shading and the panel lines. Keep them under the paint.
	float shade = clamp(dot(seen, vec3(0.333)) * 1.12, 0.0, 1.0);
	vec3 color = mix(seen, paint * shade, part.r);
	color = mix(color, metal_color * shade, part.g);
	ALBEDO = color;
	NORMAL_MAP = texture(bumps, UV).rgb;
	ROUGHNESS = mix(mix(orm.g, 1.0 - paint_gloss, part.r), metal_roughness, part.g);
	ROUGHNESS = mix(ROUGHNESS, 0.9, part.b);
	METALLIC = mix(orm.b * (1.0 - part.r), 1.0, part.g);
	AO = orm.r;
	CLEARCOAT = part.r * 0.6;
	CLEARCOAT_ROUGHNESS = 0.1;
}
