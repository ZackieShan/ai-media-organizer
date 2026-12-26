#[compute]
#version 450

// One time step of the shallow water equations over the gutter.
//
// The gutter is a grid of cells. Each holds a depth of water and how much of
// it is moving along and across the street. Every step, water is traded
// between neighbouring cells by the laws that govern thin sheets of flowing
// water: gravity pulls it down the slope of the bed and of its own surface,
// its momentum carries it on, and the roughness of the bed holds it back.
// Nothing about the current is scripted. Pools, backwater behind a dam, the
// thin fast sheet over a drop, the standing wave below it, the surge when a
// dam goes and the wash from a car all come out of these few lines.
//
// The scheme is a first-order finite volume method with hydrostatic
// reconstruction (Audusse et al. 2004) and an HLL flux. It keeps still water
// still over any bed, never makes depth negative, and copes with dry ground,
// steps and walls.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

// depth, depth * speed along, depth * speed across, foam
layout(rgba32f, set = 0, binding = 0) uniform restrict readonly image2D state_in;
layout(rgba32f, set = 0, binding = 1) uniform restrict writeonly image2D state_out;
// bed height, Manning roughness, steady inflow (m/s), storm inflow (m/s at full storm)
layout(rgba32f, set = 0, binding = 2) uniform restrict readonly image2D bed_map;
// speed along and across of inflowing water, drain rate (1/s), unused
layout(rgba32f, set = 0, binding = 3) uniform restrict readonly image2D aux_map;

const int BRUSHES = 12;
const int PADDLES = 48;

layout(set = 0, binding = 4, std140) uniform Params {
	float dt;
	float dx;
	float dy;
	float storm;
	float inflow_depth;
	float inflow_low;
	float inflow_slope;
	float gravity;
	float dry;
	float max_speed;
	float brush_count;
	float offset_min;
	// centre distance, centre offset, reach along, reach across
	vec4 brush_place[BRUSHES];
	// water added (m/s), its speed along, its speed across, shove (1/s)
	vec4 brush_push[BRUSHES];
	// pull of the wind on the surface along and across (m2/s2), how many paddles, unused
	vec4 wind;
	// the box all the paddles lie in: least distance and offset, greatest distance and offset
	vec4 paddle_box;
	// centre distance, centre offset, reach along, reach across
	vec4 paddle_place[PADDLES];
	// its own speed along and across, hold on the water (m/s), unused
	vec4 paddle_push[PADDLES];
	// speed the added water spreads outward from the middle at (m/s), unused
	vec4 brush_more[BRUSHES];
} p;

// Water traded across the edge between a cell on the left and one on the
// right. Each is (depth, depth * speed across the edge, depth * speed along
// it). Also gives the push of each cell's own depth against a step in the bed.
vec3 trade(vec3 left, float bed_left, vec3 right, float bed_right, out float push_left, out float push_right) {
	float g = p.gravity;
	float step_top = max(bed_left, bed_right);
	float h_left = max(left.x + bed_left - step_top, 0.0);
	float h_right = max(right.x + bed_right - step_top, 0.0);
	push_left = 0.5 * g * (left.x * left.x - h_left * h_left);
	push_right = 0.5 * g * (right.x * right.x - h_right * h_right);
	bool dry_left = h_left <= p.dry;
	bool dry_right = h_right <= p.dry;
	if (dry_left && dry_right) {
		return vec3(0.0);
	}
	vec2 speed_left = left.x > p.dry ? left.yz / left.x : vec2(0.0);
	vec2 speed_right = right.x > p.dry ? right.yz / right.x : vec2(0.0);
	float wave_left = sqrt(g * h_left);
	float wave_right = sqrt(g * h_right);
	float slowest = min(speed_left.x - wave_left, speed_right.x - wave_right);
	float fastest = max(speed_left.x + wave_left, speed_right.x + wave_right);
	if (dry_left) {
		slowest = speed_right.x - 2.0 * wave_right;
		fastest = speed_right.x + wave_right;
	} else if (dry_right) {
		slowest = speed_left.x - wave_left;
		fastest = speed_left.x + 2.0 * wave_left;
	}
	vec2 flux_left = vec2(h_left * speed_left.x, h_left * speed_left.x * speed_left.x + 0.5 * g * h_left * h_left);
	vec2 flux_right = vec2(h_right * speed_right.x, h_right * speed_right.x * speed_right.x + 0.5 * g * h_right * h_right);
	vec2 flux;
	if (slowest >= 0.0) {
		flux = flux_left;
	} else if (fastest <= 0.0) {
		flux = flux_right;
	} else {
		flux = (fastest * flux_left - slowest * flux_right
				+ slowest * fastest * (vec2(h_right, h_right * speed_right.x) - vec2(h_left, h_left * speed_left.x)))
				/ (fastest - slowest);
	}
	// Sideways motion rides along with whichever water crosses the edge.
	return vec3(flux, flux.x * (flux.x >= 0.0 ? speed_left.y : speed_right.y));
}

void main() {
	ivec2 size = imageSize(state_in);
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (at.x >= size.x || at.y >= size.y) {
		return;
	}
	vec4 bed = imageLoad(bed_map, at);
	vec4 aux = imageLoad(aux_map, at);

	// The top of the block: the storm feeds the gutter here, at the depth and
	// speed water settles to on this slope.
	if (at.x == 0) {
		float depth = max(p.inflow_low + p.inflow_depth - bed.x, 0.0);
		float speed = pow(depth, 2.0 / 3.0) * sqrt(p.inflow_slope) / bed.y;
		imageStore(state_out, at, vec4(depth, depth * speed, 0.0, 0.0));
		return;
	}

	ivec2 last = size - 1;
	vec4 here = imageLoad(state_in, at);
	vec4 west = imageLoad(state_in, ivec2(at.x - 1, at.y));
	vec4 east = imageLoad(state_in, ivec2(min(at.x + 1, last.x), at.y));
	vec4 south = imageLoad(state_in, ivec2(at.x, max(at.y - 1, 0)));
	vec4 north = imageLoad(state_in, ivec2(at.x, min(at.y + 1, last.y)));
	float feed = bed.z + bed.w * p.storm;

	// Most of the street is dry most of the time. Dry ground with dry
	// ground all round it and nothing arriving stays dry.
	vec2 place = vec2((float(at.x) + 0.5) * p.dx, p.offset_min + (float(at.y) + 0.5) * p.dy);
	// Is anything being poured or stirred here this step?
	bool brushed = false;
	for (int i = 0; i < BRUSHES; i++) {
		if (float(i) >= p.brush_count) {
			break;
		}
		vec2 from_brush = (place - p.brush_place[i].xy) / p.brush_place[i].zw;
		brushed = brushed || dot(from_brush, from_brush) < 1.0;
	}
	if (max(max(max(here.x, west.x), max(east.x, south.x)), north.x) <= p.dry && feed <= 0.0 && !brushed) {
		imageStore(state_out, at, vec4(0.0));
		return;
	}

	// Past the side edges the world is a wall. Past the downstream end the
	// water simply runs on, and none ever comes back: water heading back up
	// the street there meets a wall too. Without that, a pool sloshing at
	// the bottom of the street would draw in water without end.
	if (at.x == last.x) {
		east.y = abs(east.y);
	}
	if (at.y == 0) {
		south.z = -south.z;
	}
	if (at.y == last.y) {
		north.z = -north.z;
	}
	float bed_here = bed.x;
	float bed_west = imageLoad(bed_map, ivec2(at.x - 1, at.y)).x;
	float bed_east = imageLoad(bed_map, ivec2(min(at.x + 1, last.x), at.y)).x;
	float bed_south = imageLoad(bed_map, ivec2(at.x, max(at.y - 1, 0))).x;
	float bed_north = imageLoad(bed_map, ivec2(at.x, min(at.y + 1, last.y))).x;

	float push_a, push_b;
	// Along the street.
	vec3 from_west = trade(west.xyz, bed_west, here.xyz, bed_here, push_a, push_b);
	float west_push = push_b;
	vec3 to_east = trade(here.xyz, bed_here, east.xyz, bed_east, push_a, push_b);
	float east_push = push_a;
	// Across it. Here the speed across the edge is the second of the pair.
	vec3 from_south = trade(south.xzy, bed_south, here.xzy, bed_here, push_a, push_b);
	float south_push = push_b;
	vec3 to_north = trade(here.xzy, bed_here, north.xzy, bed_north, push_a, push_b);
	float north_push = push_a;

	float along = p.dt / p.dx;
	float across = p.dt / p.dy;
	float depth = here.x - along * (to_east.x - from_west.x) - across * (to_north.x - from_south.x);
	vec2 moving = here.yz;
	moving.x -= along * ((to_east.y + east_push) - (from_west.y + west_push)) + across * (to_north.z - from_south.z);
	moving.y -= along * (to_east.z - from_west.z) + across * ((to_north.y + north_push) - (from_south.y + south_push));
	depth = max(depth, 0.0);

	// Water arriving from a hose, a pipe or the road, and water going down a drain.
	float arriving = feed * p.dt;
	depth += arriving;
	moving += arriving * aux.xy;
	if (aux.z > 0.0) {
		float kept = exp(-aux.z * p.dt);
		depth *= kept;
		moving *= kept;
	}

	// Passing things: the wash from a car's tyre, a frog jumping in.
	float stirred = 0.0;
	for (int i = 0; i < BRUSHES; i++) {
		if (float(i) >= p.brush_count) {
			break;
		}
		vec2 from_middle = place - p.brush_place[i].xy;
		vec2 from_centre = from_middle / p.brush_place[i].zw;
		float reach = max(1.0 - dot(from_centre, from_centre), 0.0);
		if (reach <= 0.0) {
			continue;
		}
		reach *= reach;
		// Water that lands from above has nowhere to go but outward, so
		// it leaves the middle of the landing in every direction.
		float out_by = length(from_centre);
		vec2 arriving_at = p.brush_push[i].yz;
		if (out_by > 0.001) {
			arriving_at += normalize(from_middle) * p.brush_more[i].x * min(out_by * 2.0, 1.0);
		}
		float added = p.brush_push[i].x * p.dt * reach;
		depth += added;
		moving += added * arriving_at;
		float shove = clamp(p.brush_push[i].w * p.dt * reach, 0.0, 1.0);
		moving = mix(moving, depth * arriving_at, shove);
		stirred = max(stirred, reach * min(p.brush_push[i].w * 0.02 + p.brush_push[i].x * 2.5, 0.85));
	}

	// Things in the water hold it back: a boat, a can, a raft jammed across
	// the channel. Each bit of hull drags the water under it toward its own
	// speed, exactly as hard as the water drags on it. So water backs up
	// behind a jam, and a boat leaves slack water in its wake.
	if (depth > p.dry && place.x > p.paddle_box.x && place.x < p.paddle_box.z
			&& place.y > p.paddle_box.y && place.y < p.paddle_box.w) {
		for (int i = 0; i < PADDLES; i++) {
			if (float(i) >= p.wind.z) {
				break;
			}
			vec2 from_centre = (place - p.paddle_place[i].xy) / p.paddle_place[i].zw;
			float reach = max(1.0 - dot(from_centre, from_centre), 0.0);
			if (reach <= 0.0) {
				continue;
			}
			float held = 1.0 - exp(-p.paddle_push[i].z * reach * reach * p.dt / max(depth, 0.002));
			moving = mix(moving, depth * p.paddle_push[i].xy, held);
		}
	}

	// The bed drags on the water: Manning's law, strongest where it runs thin.
	float foam = 0.0;
	if (depth > p.dry) {
		// And the wind drags on its top.
		moving += p.wind.xy * p.dt;
		vec2 speed = moving / depth;
		float pace = length(speed);
		float drag = 1.0 + p.dt * p.gravity * bed.y * bed.y * pace / (depth * pow(depth, 1.0 / 3.0));
		speed /= drag;
		pace /= drag;
		if (pace > p.max_speed) {
			speed *= p.max_speed / pace;
		}
		moving = speed * depth;

		// Foam is made where the surface is steep (a jump, the foot of a
		// fall, a wave breaking on the curb) and where water is thrown in.
		// It rides downstream and fades.
		float surface_here = bed_here + here.x;
		float west_surface = west.x > p.dry ? bed_west + west.x : surface_here;
		float east_surface = east.x > p.dry ? bed_east + east.x : surface_here;
		float south_surface = south.x > p.dry ? bed_south + south.x : surface_here;
		float north_surface = north.x > p.dry ? bed_north + north.x : surface_here;
		vec2 tilt = vec2((east_surface - west_surface) / (2.0 * p.dx), (north_surface - south_surface) / (2.0 * p.dy));
		float made = smoothstep(0.1, 0.45, length(tilt)) * smoothstep(0.0005, 0.004, depth);
		made = max(made, stirred);
		made = max(made, smoothstep(0.004, 0.03, feed));
		vec2 carried = clamp(abs(speed) * vec2(along, across), 0.0, 1.0);
		float upstream_along = speed.x >= 0.0 ? west.w : east.w;
		float upstream_across = speed.y >= 0.0 ? south.w : north.w;
		float drifting = here.w + carried.x * (upstream_along - here.w) + carried.y * (upstream_across - here.w);
		foam = max(drifting * exp(-p.dt * 2.2), made);
	} else {
		moving = vec2(0.0);
	}
	// Numbers too small to matter are rounded off to nothing, so they cannot
	// pile up at the water's edge.
	depth = depth < 1e-7 ? 0.0 : depth;
	moving = mix(moving, vec2(0.0), lessThan(abs(moving), vec2(1e-12)));
	foam = foam < 1e-3 ? 0.0 : foam;
	imageStore(state_out, at, vec4(depth, moving, foam));
}
