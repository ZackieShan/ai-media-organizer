shader_type spatial;
render_mode cull_back;
// A boat part or a piece of junk whose look comes from pictures: colour,
// bumps, roughness and metal. On top of those it can be soaked, lit up on
// the build bench, and painted: where the picture is pale and plain, it
// takes a colour, and where it is dark or strongly coloured it is left be.

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_metal : filter_linear_mipmap, repeat_enable;
// Brings a dark picture up, so a small thing can be made out in dark water.
uniform float gain = 1.0;
uniform vec3 paint : source_color = vec3(1.0);
// A printed band in a second colour, between two heights up the model, and
// how far it swoops as it goes round. Zero height for none.
uniform vec2 band = vec2(0.0);
uniform vec3 band_color : source_color = vec3(0.95);
uniform float swoop = 0.0;
// Its shine: 1 is as pictured, less is glossier.
uniform float roughness = 1.0;
// How soaked it is, from 0 to 1, and whether what it is made of drinks at all.
uniform float soak = 0.0;
uniform float takes_water = 1.0;
// The build bench's highlight.
uniform vec3 tint : source_color = vec3(1.0);
uniform float tint_amount = 0.0;

varying vec3 own;

void vertex() {
	own = VERTEX;
}

void fragment() {
	vec4 seen = texture(picture, UV);
	vec3 orm = texture(rough_metal, UV).rgb;
	float most = max(seen.r, max(seen.g, seen.b));
	float least = min(seen.r, min(seen.g, seen.b));
	float pale = smoothstep(0.18, 0.42, most) * (1.0 - smoothstep(0.18, 0.4, (most - least) / max(most, 0.01)));
	pale *= 1.0 - smoothstep(0.4, 0.8, orm.b);
	vec3 color = paint;
	float at = own.y + swoop * sin(atan(own.z, own.x));
	float printed = smoothstep(band.x - 0.0003, band.x + 0.0003, at) * (1.0 - smoothstep(band.y - 0.0003, band.y + 0.0003, at));
	color = mix(color, band_color, printed);
	vec3 shade = min(seen.rgb * gain, vec3(0.95)) * mix(vec3(1.0), color, pale);
	float wet = soak * takes_water;
	shade *= mix(1.0, 0.5, wet);
	ALBEDO = mix(shade, tint, tint_amount);
	NORMAL_MAP = texture(bumps, UV).rgb;
	AO = mix(1.0, orm.r, 0.8);
	ROUGHNESS = mix(orm.g * roughness, 0.3, wet);
	METALLIC = orm.b * (1.0 - tint_amount);
}
