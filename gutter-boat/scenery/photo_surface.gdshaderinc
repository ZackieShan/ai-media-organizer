// A modelled thing (the bark of a tree, a roof, a boarded wall) with the
// detail of a photograph laid over its own colour. The photographs are in
// art/textures and in the public domain. The models are not unwrapped, so
// the photograph is laid on by where the surface is: a flat face gets it
// square on, with its rows level whichever way the face looks, and a round
// thing gets it from three sides, blended. Where is measured in the world,
// so no two fence panels match, or on the model, so the photograph's
// boards can sit on the boards that are modelled.
//
// Only the photograph's light and dark and a little of its hue are used,
// divided by how bright it is on the whole, so the colour the model was
// given (a house's paint, the mottling painted on a trunk) is kept.

/// The colour the model gave this surface. Colours painted on the model's corners multiply it.
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
/// The photograph: its colour, its bumps, and a packed picture with the shade of its hollows in red and its roughness in green.
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_arm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
/// How much surface one copy covers, in metres: across it and up it. And how far it is slid, the same way.
uniform vec2 grain_size = vec2(1.0, 1.0);
uniform vec2 grain_shift = vec2(0.0, 0.0);
/// 1 measures where the surface is on the model, 0 in the world.
uniform float on_model = 0.0;
/// How bright the photograph is on the whole, and how dark its picture of the hollows is on the whole.
uniform float grain_mean = 0.1;
uniform float grain_hollow = 1.0;
/// How deep its bumps look.
uniform float grain_relief = 1.0;
/// How much of its own hue shows: 0 is only its light and dark.
uniform float grain_hue : hint_range(0.0, 1.0) = 0.3;
/// How strongly it shows at all.
uniform float grain_depth : hint_range(0.0, 1.0) = 1.0;
/// 1 for round things (a trunk), 0 for things with flat faces (a wall, a roof).
uniform float rounded = 0.0;
/// 1 lays the photograph on its side, for boards that stand up.
uniform float on_its_side = 0.0;
/// Nobody sets this. Most renderers hand a shader its colours as amounts of light, and this then reads about 0.2.
/// The Compatibility renderer hands them over as the screen stores them, and this then reads 0.5.
uniform vec3 colour_check : source_color = vec3(0.5);

// Where the surface is and which way it faces, on the model or in the world.
varying vec3 laid_at;
varying vec3 laid_normal;

// A tree's trunk and boughs move in the wind with its leaves. Nothing else leans.
#include "sway.gdshaderinc"

void vertex() {
	if (on_model > 0.5) {
		laid_at = VERTEX;
		laid_normal = NORMAL;
	} else {
		laid_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		laid_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	}
	// The photograph stays where it was laid: the bark does not swim as the bough moves.
	if (sway_lean > 0.0) {
		VERTEX = sway_vertex(MODEL_MATRIX, VERTEX);
	}
}

void fragment() {
	vec3 facing = normalize(laid_normal);
	if (!FRONT_FACING) {
		facing = -facing;
	}
	vec3 photo;
	vec3 parts;
	// Which way the photograph's bumps lean the surface, in the world.
	vec3 lean;
	if (rounded > 0.5) {
		// Seen from the two sides and from above. Each look has the photograph upright.
		vec3 share = pow(abs(facing), vec3(4.0));
		share /= share.x + share.y + share.z;
		vec3 across_x = vec3(0.0, 0.0, -sign(facing.x));
		vec3 across_z = vec3(sign(facing.z), 0.0, 0.0);
		vec2 at_x = vec2(dot(laid_at, across_x), -laid_at.y) / grain_size;
		vec2 at_z = vec2(dot(laid_at, across_z), -laid_at.y) / grain_size;
		vec2 at_y = laid_at.xz / grain_size;
		photo = texture(grain_map, at_x).rgb * share.x + texture(grain_map, at_z).rgb * share.z + texture(grain_map, at_y).rgb * share.y;
		parts = texture(grain_arm, at_x).rgb * share.x + texture(grain_arm, at_z).rgb * share.z + texture(grain_arm, at_y).rgb * share.y;
		vec2 lean_x = texture(grain_normal, at_x).xy * 2.0 - 1.0;
		vec2 lean_z = texture(grain_normal, at_z).xy * 2.0 - 1.0;
		vec2 lean_y = texture(grain_normal, at_y).xy * 2.0 - 1.0;
		lean = share.x * (lean_x.x * across_x + lean_x.y * vec3(0.0, 1.0, 0.0));
		lean += share.z * (lean_z.x * across_z + lean_z.y * vec3(0.0, 1.0, 0.0));
		lean += share.y * (lean_y.x * vec3(1.0, 0.0, 0.0) + lean_y.y * vec3(0.0, 0.0, -1.0));
	} else {
		// Across the face is level. Up the face is as near to straight up as the face allows.
		vec3 across = cross(vec3(0.0, 1.0, 0.0), facing);
		across = dot(across, across) > 0.0004 ? normalize(across) : vec3(1.0, 0.0, 0.0);
		vec3 up_it = cross(facing, across);
		vec3 right = across;
		vec3 top = up_it;
		if (on_its_side > 0.5) {
			right = up_it;
			top = -across;
		}
		vec2 at = (vec2(dot(laid_at, right), -dot(laid_at, top)) + grain_shift) / grain_size;
		photo = texture(grain_map, at).rgb;
		parts = texture(grain_arm, at).rgb;
		vec2 leans = texture(grain_normal, at).xy * 2.0 - 1.0;
		lean = leans.x * right + leans.y * top;
	}
	// The sums below are sums of light. Where colours come as the screen stores them, the photograph is turned
	// into light first, and the answer is turned back at the end.
	bool as_stored = colour_check.r > 0.35;
	if (as_stored) {
		photo = pow(photo, vec3(2.2));
	}
	float bright = dot(photo, vec3(0.2126, 0.7152, 0.0722));
	vec3 detail = clamp(mix(vec3(bright), photo, grain_hue) / grain_mean, 0.2, 2.2);
	// The hollows are darker than the rest, but the surface on the whole is no darker for it.
	detail *= clamp(mix(1.0, parts.r / grain_hollow, 0.6), 0.4, 1.3);
	// The colours painted on the model's corners are amounts of light too.
	vec3 shown = COLOR.rgb * mix(vec3(1.0), detail, grain_depth);
	if (as_stored) {
		shown = pow(shown, vec3(1.0 / 2.2));
	}
	ALBEDO = tint * shown;
	ROUGHNESS = clamp(mix(roughness, parts.g, 0.5 * grain_depth), 0.25, 1.0);
	vec3 leaned = normalize(facing + lean * grain_relief * grain_depth);
	if (on_model > 0.5) {
		leaned = normalize(MODEL_NORMAL_MATRIX * leaned);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(leaned, 0.0)).xyz);
}
