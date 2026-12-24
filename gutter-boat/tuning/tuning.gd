class_name Tuning
extends Resource
## Every tuning number in the game. Edit res://tuning/tuning.tres in the
## inspector. Lengths are metres, speeds are metres per second.

@export_group("Gutter shape")
## Height of the sidewalk above the lowest line of the gutter.
@export_range(0.05, 0.4, 0.005, "suffix:m") var curb_height: float = 0.15
## How far the gutter bed rises where it meets the curb face.
@export_range(0.0, 0.1, 0.005, "suffix:m") var curb_fillet_height: float = 0.03
## Distance from the curb face to the deepest line of the gutter.
@export_range(0.05, 0.6, 0.01, "suffix:m") var channel_offset: float = 0.22
## Distance from the curb face to where the gutter pan meets the road.
@export_range(0.3, 2.0, 0.01, "suffix:m") var pan_width: float = 0.75
## Rise per metre across the gutter pan. Steeper keeps the water narrow.
@export_range(0.0, 0.5, 0.005) var pan_slope: float = 0.15
## Rise per metre across the road.
@export_range(0.0, 0.2, 0.005) var road_slope: float = 0.04
## Width of road built beside the gutter.
@export_range(1.0, 8.0, 0.1, "suffix:m") var road_width: float = 3.5
## Width of sidewalk built behind the curb.
@export_range(0.5, 4.0, 0.1, "suffix:m") var sidewalk_width: float = 1.6
## Length of each flat-shaded slab of street along the gutter.
@export_range(0.2, 2.0, 0.05, "suffix:m") var street_segment_length: float = 0.5

@export_group("Storm")
## How long the storm lasts from first drops to the rain stopping.
@export_range(10.0, 900.0, 1.0, "suffix:s") var storm_length: float = 180.0
## Storm strength over the length of the storm. Left is the start, right is
## the end, 0 is drizzle and 1 is downpour.
@export var storm_curve: Curve
## How much one press of the debug storm keys changes the storm.
@export_range(0.01, 0.5, 0.01) var storm_key_step: float = 0.05

@export_group("Rain")
## Number of rain streaks in the air in a downpour.
@export_range(100, 20000, 50) var rain_drops: int = 2600
## Share of those still falling in a drizzle.
@export_range(0.0, 1.0, 0.01) var rain_drizzle_share: float = 0.12
## How fast the rain falls.
@export_range(1.0, 30.0, 0.1, "suffix:m/s") var rain_speed: float = 9.0
## Height the rain falls from, above the camera.
@export_range(1.0, 20.0, 0.1, "suffix:m") var rain_fall_height: float = 5.0
## Width of the patch of rain kept around the camera.
@export_range(2.0, 40.0, 0.5, "suffix:m") var rain_area: float = 9.0
## How far the rain leans with the wind.
@export_range(0.0, 1.0, 0.01) var rain_slant: float = 0.12
## Length of a rain streak.
@export_range(0.02, 2.0, 0.01, "suffix:m") var rain_streak_length: float = 0.3
## Width of a rain streak.
@export_range(0.001, 0.1, 0.001, "suffix:m") var rain_streak_width: float = 0.009
## Colour of the rain. Alpha is how solid each streak is.
@export var rain_color: Color = Color(0.92, 0.95, 1.0, 0.4)
## How thickly raindrops speckle the water in a downpour.
@export_range(0.0, 1.0, 0.01) var rain_speckle: float = 0.5

@export_group("Water level and current")
## Water depth over the deepest line of the gutter in a drizzle.
@export_range(0.0, 0.1, 0.001, "suffix:m") var depth_drizzle: float = 0.012
## Water depth over the deepest line of the gutter in a downpour.
@export_range(0.02, 0.3, 0.001, "suffix:m") var depth_downpour: float = 0.1
## Current speed over the deepest line in a drizzle.
@export_range(0.0, 2.0, 0.01, "suffix:m/s") var speed_drizzle: float = 0.25
## Current speed over the deepest line in a downpour.
@export_range(0.5, 6.0, 0.01, "suffix:m/s") var speed_downpour: float = 2.6
## How quickly the current slows toward the shallow edges.
## 0 is the same speed everywhere, 1 is proportional to depth.
@export_range(0.0, 2.0, 0.01) var depth_speed_exponent: float = 0.6
## Sideways pull back toward the deepest line, per metre off it.
@export_range(0.0, 4.0, 0.01) var channel_pull: float = 0.9
## Cap on that sideways pull, as a fraction of the local current speed.
@export_range(0.0, 1.0, 0.01) var channel_pull_limit: float = 0.35
## Sideways wander of the current, as a fraction of the local speed.
@export_range(0.0, 0.6, 0.01) var turbulence: float = 0.14
## Distance along the gutter between one swirl and the next.
@export_range(0.5, 10.0, 0.1, "suffix:m") var turbulence_length: float = 2.6
## How fast the swirls change over time.
@export_range(0.0, 3.0, 0.01) var turbulence_rate: float = 0.6

@export_group("Waves")
## Wave height in a drizzle.
@export_range(0.0, 0.02, 0.0005, "suffix:m") var wave_height_drizzle: float = 0.001
## Wave height in a downpour.
@export_range(0.0, 0.06, 0.0005, "suffix:m") var wave_height_downpour: float = 0.012
## Spacing of the standing riffles that stay put while the water runs through.
@export_range(0.2, 4.0, 0.01, "suffix:m") var riffle_length: float = 0.85
## Spacing of the travelling chop.
@export_range(0.1, 4.0, 0.01, "suffix:m") var chop_length: float = 0.47
## Speed the chop travels downstream.
@export_range(0.0, 6.0, 0.01, "suffix:m/s") var chop_speed: float = 1.3
## Size of the small fast ripples that ride the current, as a share of the wave height.
@export_range(0.0, 1.0, 0.01) var ripple_share: float = 0.3
## Spacing of those ripples.
@export_range(0.1, 2.0, 0.01, "suffix:m") var ripple_length: float = 0.41
## Waves never get taller than this fraction of the local depth.
@export_range(0.0, 1.0, 0.01) var wave_depth_limit: float = 0.35

@export_group("Water look")
## How far out from the curb the water surface is built.
@export_range(0.5, 5.0, 0.05, "suffix:m") var water_reach: float = 2.0
## Length of each chunky facet of water along the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var facet_length: float = 0.14
## Width of each facet across the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var facet_width: float = 0.1
## How uneven the facets are. 0 is a neat grid.
@export_range(0.0, 0.45, 0.01) var facet_jitter: float = 0.3
## How strongly facets are pushed lighter or darker by their tilt.
@export_range(0.0, 1.0, 0.01) var facet_contrast: float = 0.5
## Colour of deep water.
@export var water_deep_color: Color = Color(0.08, 0.47, 0.6)
## Colour of shallow water.
@export var water_shallow_color: Color = Color(0.42, 0.8, 0.76)
## Colour of foam and streaks.
@export var foam_color: Color = Color(0.94, 0.98, 0.96)
## Depth at which the water reaches its deep colour.
@export_range(0.01, 0.3, 0.005, "suffix:m") var water_deep_depth: float = 0.07
## How see-through deep water is. 1 is solid.
@export_range(0.0, 1.0, 0.01) var water_opacity_deep: float = 0.9
## How see-through shallow water is.
@export_range(0.0, 1.0, 0.01) var water_opacity_shallow: float = 0.55
## Water shallower than this shows as a foam line along the shore.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var shore_foam_depth: float = 0.005
## How much of the surface carries foam streaks, from none to crowded.
@export_range(0.0, 1.0, 0.01) var streak_amount: float = 0.2
## Length of a foam streak.
@export_range(0.05, 2.0, 0.01, "suffix:m") var streak_length: float = 0.11
## Width of a foam streak.
@export_range(0.01, 0.3, 0.005, "suffix:m") var streak_width: float = 0.016
## How solid the foam streaks are.
@export_range(0.0, 1.0, 0.01) var streak_strength: float = 0.45
## How readily rough water turns white. Lower shows more white water.
@export_range(0.1, 4.0, 0.05) var white_water_threshold: float = 0.9
## How glossy the water is. Lower is shinier.
@export_range(0.02, 1.0, 0.01) var water_roughness: float = 0.22

@export_group("Floating")
## How hard the water drags a hull sideways and downstream toward the current.
@export_range(0.0, 20.0, 0.1) var water_drag_horizontal: float = 4.5
## How much the current's drag tips a hull over, as well as turning it.
## 0 only turns it, 1 is full physical tipping (things roll over at launch).
@export_range(0.0, 1.0, 0.01) var drag_tipping: float = 0.25
## How hard the water damps bobbing up and down.
@export_range(0.0, 80.0, 0.5) var water_drag_vertical: float = 30.0
## Spin damping while fully wet. Stability adds to this.
@export_range(0.0, 20.0, 0.1) var water_spin_damping: float = 2.0
## Spin damping in the air.
@export_range(0.0, 5.0, 0.05) var air_spin_damping: float = 0.1
## How far a fully stable hull's centre of mass drops, as a fraction of its float depth.
@export_range(0.0, 2.0, 0.01) var stability_keel: float = 0.6
## Extra spin damping a fully stable hull gets while wet.
@export_range(0.0, 20.0, 0.1) var stability_spin_damping: float = 4.0

@export_group("Leaf dam")
## Distance along the gutter where the leaf dam sits.
@export_range(0.0, 60.0, 0.1, "suffix:m") var leaf_dam_distance: float = 12.0
## How far out from the curb the dam reaches.
@export_range(0.3, 3.0, 0.05, "suffix:m") var leaf_dam_width: float = 1.3
## Height of the heap of leaves.
@export_range(0.03, 0.4, 0.005, "suffix:m") var leaf_dam_height: float = 0.17
## Thickness of the heap along the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var leaf_dam_thickness: float = 0.3
## How far upstream the water backs up behind the dam.
@export_range(0.5, 15.0, 0.1, "suffix:m") var leaf_dam_pool_length: float = 5.0
## How many times deeper the water is right behind the dam.
@export_range(1.0, 3.0, 0.01) var leaf_dam_pool_depth: float = 1.3
## Share of the current that still trickles through the dam.
@export_range(0.0, 1.0, 0.01) var leaf_dam_leak: float = 0.12
## How far downstream the gutter runs thin below the dam.
@export_range(0.5, 15.0, 0.1, "suffix:m") var leaf_dam_starve_length: float = 6.0
## Share of its usual depth the water has right below the dam.
@export_range(0.0, 1.0, 0.01) var leaf_dam_starve_depth: float = 0.55
## How long the dam takes to wash away once poked.
@export_range(0.1, 5.0, 0.1, "suffix:s") var leaf_dam_clear_time: float = 1.2

@export_group("Tire")
## Distance along the gutter where the tire stands.
@export_range(0.0, 60.0, 0.1, "suffix:m") var tire_distance: float = 21.0
## Gap between the curb and the tire, where the chute runs.
@export_range(0.15, 1.0, 0.01, "suffix:m") var tire_gap: float = 0.36
## Width of the tire.
@export_range(0.05, 0.5, 0.01, "suffix:m") var tire_width: float = 0.2
## Radius of the tire.
@export_range(0.1, 0.6, 0.01, "suffix:m") var tire_radius: float = 0.3
## How many times faster the water runs through the chute.
@export_range(1.0, 4.0, 0.05) var tire_chute_speed: float = 1.5
## Length of the chute.
@export_range(0.3, 4.0, 0.05, "suffix:m") var tire_chute_length: float = 1.2
## How rough the water is coming out of the chute. 1 doubles the waves.
@export_range(0.0, 4.0, 0.05) var tire_roughness: float = 1.0

@export_group("Driveway dip")
## Distance along the gutter where the bed drops away.
@export_range(0.0, 60.0, 0.1, "suffix:m") var dip_distance: float = 30.0
## Height of the drop.
@export_range(0.0, 0.3, 0.005, "suffix:m") var dip_drop: float = 0.07
## Length of the ramp the water runs down.
@export_range(0.05, 2.0, 0.01, "suffix:m") var dip_ramp_length: float = 0.3
## Length of the gentle hump leading up to the drop.
@export_range(0.5, 15.0, 0.1, "suffix:m") var dip_approach_length: float = 5.0
## How many times faster the water runs down the drop.
@export_range(1.0, 4.0, 0.05) var dip_speed: float = 1.3
## How rough the water is at the foot of the drop. 1 doubles the waves.
@export_range(0.0, 4.0, 0.05) var dip_roughness: float = 1.6
## Width of the driveway that crosses the sidewalk above the drop.
@export_range(1.0, 8.0, 0.1, "suffix:m") var driveway_width: float = 3.4

@export_group("Storm drain")
## Length of the drain opening in the curb.
@export_range(0.3, 5.0, 0.05, "suffix:m") var drain_length: float = 1.6
## Height of the drain opening.
@export_range(0.03, 0.14, 0.005, "suffix:m") var drain_height: float = 0.11
## Distance from the far end of the opening to the end of the block.
@export_range(0.2, 5.0, 0.05, "suffix:m") var drain_end_margin: float = 0.7
## How far the street rises past the drain to close off the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var drain_end_rise: float = 0.22
## How hard the water is drawn in toward the opening, as a share of its speed.
@export_range(0.0, 2.0, 0.01) var drain_pull: float = 0.8
## A boat this close to the curb beside the opening is swallowed.
@export_range(0.1, 2.0, 0.01, "suffix:m") var drain_catch_width: float = 0.5
## How long a boat takes to slip down the drain.
@export_range(0.1, 3.0, 0.05, "suffix:s") var drain_swallow_time: float = 0.6

@export_group("Stick")
## How far from the camera the stick can reach.
@export_range(0.5, 10.0, 0.1, "suffix:m") var stick_reach: float = 2.6
## How high above the water the stick's tip waits.
@export_range(0.0, 0.5, 0.005, "suffix:m") var stick_hover: float = 0.07
## How long a jab takes to go down and come back.
@export_range(0.05, 1.0, 0.01, "suffix:s") var stick_jab_time: float = 0.22
## How hard a poke's ring pushes the water outward.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var poke_push: float = 2.4
## Height of a poke's ring.
@export_range(0.0, 0.05, 0.001, "suffix:m") var poke_height: float = 0.012
## How fast a poke's ring spreads.
@export_range(0.1, 5.0, 0.05, "suffix:m/s") var poke_ring_speed: float = 0.9
## Thickness of a poke's ring.
@export_range(0.01, 0.5, 0.005, "suffix:m") var poke_ring_thickness: float = 0.08
## How long a poke's ring lasts.
@export_range(0.1, 3.0, 0.05, "suffix:s") var poke_life: float = 0.7
## How hard a dragged wave pushes the water along.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var wave_push: float = 2.0
## Height of a dragged wave.
@export_range(0.0, 0.05, 0.001, "suffix:m") var wave_height: float = 0.014
## How fast a dragged wave travels.
@export_range(0.1, 5.0, 0.05, "suffix:m/s") var wave_speed: float = 1.1
## Thickness of a dragged wave's crest.
@export_range(0.01, 0.5, 0.005, "suffix:m") var wave_thickness: float = 0.07
## Half the length of a dragged wave's front.
@export_range(0.05, 1.0, 0.01, "suffix:m") var wave_half_length: float = 0.2
## How long a dragged wave lasts.
@export_range(0.1, 3.0, 0.05, "suffix:s") var wave_life: float = 0.9
## How far the stick must drag across the water to send each wave.
@export_range(0.02, 1.0, 0.01, "suffix:m") var wave_spacing: float = 0.14
## Pokes and waves reach full strength in water at least this deep.
@export_range(0.005, 0.1, 0.001, "suffix:m") var pulse_full_depth: float = 0.02

@export_group("Sogginess")
## Share of its lift a hull keeps when soaked through. Low enough and it sinks.
@export_range(0.0, 1.0, 0.01) var soggy_lift: float = 0.15
## How many times faster a hull soaks when the waves are as tall as its sides.
@export_range(0.0, 50.0, 0.5) var splash_soak_boost: float = 5.0
## How many times faster a hull soaks when water is pouring over every side.
@export_range(0.0, 50.0, 0.5) var swamp_soak_boost: float = 12.0
## How long a hull must be too soggy to float before it counts as sunk.
@export_range(0.0, 10.0, 0.1, "suffix:s") var sink_delay: float = 1.5

@export_group("Stranding")
## A hull moving slower than this may be stranded.
@export_range(0.0, 0.5, 0.005, "suffix:m/s") var strand_speed: float = 0.04
## A hull is aground when the water carries less than this share of its weight.
@export_range(0.0, 1.0, 0.01) var aground_share: float = 0.8
## How long a hull must sit aground and stopped before it counts as stranded.
@export_range(0.5, 20.0, 0.5, "suffix:s") var strand_delay: float = 4.0

@export_group("Paper boat")
## Length of the paper boat, tip to tip.
@export_range(0.05, 0.5, 0.005, "suffix:m") var paper_boat_length: float = 0.22
## Width of the paper boat at the middle.
@export_range(0.03, 0.3, 0.005, "suffix:m") var paper_boat_beam: float = 0.095
## Height of the paper boat's sides.
@export_range(0.01, 0.1, 0.001, "suffix:m") var paper_boat_side_height: float = 0.038

@export_group("Launch")
## Distance from the top of the block where a boat is dropped in.
@export_range(0.0, 10.0, 0.1, "suffix:m") var launch_distance: float = 1.0
## Height above the water the boat is dropped from.
@export_range(0.0, 1.0, 0.01, "suffix:m") var launch_drop_height: float = 0.06

@export_group("Camera")
## Camera height above the gutter.
@export_range(0.1, 3.0, 0.01, "suffix:m") var camera_height: float = 0.32
## How far out from the curb, on the road, the camera runs.
@export_range(0.5, 6.0, 0.01, "suffix:m") var camera_side_distance: float = 0.6
## How far upstream of the boat the camera runs.
@export_range(-3.0, 3.0, 0.01, "suffix:m") var camera_trail_distance: float = 0.7
## How far downstream of the boat the camera looks.
@export_range(0.0, 4.0, 0.01, "suffix:m") var camera_look_ahead: float = 0.45
## Top speed of the camera, a kid's running pace.
@export_range(0.5, 8.0, 0.05, "suffix:m/s") var camera_run_speed: float = 3.2
## How eagerly the camera closes the gap to the boat.
@export_range(0.1, 10.0, 0.1) var camera_catch_up: float = 6.0
## How quickly the camera's aim settles on the boat.
@export_range(0.5, 20.0, 0.1) var camera_aim_smoothing: float = 6.0
## Vertical field of view.
@export_range(20.0, 100.0, 0.5, "suffix:deg") var camera_fov: float = 42.0

@export_group("Debug arrows")
## Spacing of flow arrows along the gutter.
@export_range(0.1, 2.0, 0.05, "suffix:m") var arrow_spacing_along: float = 0.4
## Spacing of flow arrows across the gutter.
@export_range(0.03, 0.5, 0.01, "suffix:m") var arrow_spacing_across: float = 0.11
## How far out from the curb arrows are drawn.
@export_range(0.3, 4.0, 0.05, "suffix:m") var arrow_reach: float = 1.3
## Arrow length for each metre per second of current.
@export_range(0.01, 0.5, 0.005) var arrow_length_per_speed: float = 0.11
## Arrow width.
@export_range(0.01, 0.2, 0.005, "suffix:m") var arrow_width: float = 0.05
## How many times a second each arrow is refreshed.
@export_range(1.0, 60.0, 1.0, "suffix:Hz") var arrow_refresh_rate: float = 20.0

@export_group("Materials")
## The wooden test block used while the water is being tuned.
@export var test_block: BoatMaterial
## Folded newspaper. Light, rides high, soaks through.
@export var paper: BoatMaterial
