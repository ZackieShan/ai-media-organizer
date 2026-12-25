class_name Tuning
extends Resource
## Every tuning number in the game. Edit res://tuning/tuning.tres in the
## inspector. Lengths are metres, speeds are metres per second.

@export_group("Gutter shape")
## Height of the sidewalk above the lowest line of the gutter.
@export_range(0.05, 0.4, 0.005, "suffix:m") var curb_height: float = 0.15
## How far the gutter bed rises where it meets the curb face.
@export_range(0.0, 0.1, 0.005, "suffix:m") var curb_fillet_height: float = 0.03
## How round the corners of the curb are. 0 leaves them sharp.
@export_range(0.0, 0.05, 0.001, "suffix:m") var curb_rounding: float = 0.014
## Distance from the curb face to the deepest line of the gutter.
@export_range(0.05, 0.6, 0.01, "suffix:m") var channel_offset: float = 0.22
## Distance from the curb face to where the gutter pan meets the road.
@export_range(0.3, 2.0, 0.01, "suffix:m") var pan_width: float = 0.6
## Rise per metre across the gutter pan. Steeper keeps the water narrow.
@export_range(0.0, 0.5, 0.005) var pan_slope: float = 0.1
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
@export var rain_color: Color = Color(0.92, 0.95, 1.0, 0.38)
## How thickly raindrops speckle the water in a downpour.
@export_range(0.0, 1.0, 0.01) var rain_speckle: float = 0.5

@export_group("Daylight")
## Below this storm strength the sun is fully out: a sun shower.
@export_range(0.0, 1.0, 0.01) var sun_out_below: float = 0.2
## Above this storm strength the sun is gone behind the clouds.
@export_range(0.0, 1.0, 0.01) var sun_gone_above: float = 0.62
## Sky overhead in a sun shower, and at the height of the storm.
@export var sky_top_sun: Color = Color(0.3, 0.55, 0.9)
@export var sky_top_gloom: Color = Color(0.27, 0.3, 0.4)
## Sky at the horizon in a sun shower, and at the height of the storm.
@export var sky_horizon_sun: Color = Color(0.93, 0.88, 0.74)
@export var sky_horizon_gloom: Color = Color(0.55, 0.57, 0.64)
## Colour and strength of the sun in a sun shower.
@export var sun_color_sun: Color = Color(1.0, 0.92, 0.74)
@export_range(0.0, 4.0, 0.05) var sun_energy_sun: float = 1.5
## Colour and strength of the daylight that gets through the storm clouds.
@export var sun_color_gloom: Color = Color(0.74, 0.8, 0.92)
@export_range(0.0, 4.0, 0.05) var sun_energy_gloom: float = 0.45
## Colour and strength of the light in the shade in a sun shower.
@export var ambient_color_sun: Color = Color(0.62, 0.62, 0.8)
@export_range(0.0, 4.0, 0.05) var ambient_energy_sun: float = 1.25
## Colour and strength of the light in the shade at the height of the storm.
@export var ambient_color_gloom: Color = Color(0.5, 0.56, 0.72)
@export_range(0.0, 4.0, 0.05) var ambient_energy_gloom: float = 0.9
## How hazy the air is in a sun shower, and at the height of the storm.
@export_range(0.0, 0.1, 0.0005) var fog_density_sun: float = 0.002
@export_range(0.0, 0.1, 0.0005) var fog_density_gloom: float = 0.014
## Number of clouds.
@export_range(0, 60, 1) var cloud_count: int = 18
## Width of the patch of sky the clouds drift across.
@export_range(40.0, 400.0, 5.0, "suffix:m") var cloud_spread: float = 150.0
## How fast the clouds drift.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var cloud_speed: float = 1.2
## How much the clouds swell at the height of the storm.
@export_range(1.0, 3.0, 0.05) var cloud_swell: float = 1.7
## Colour of the clouds in a sun shower, and at the height of the storm.
@export var cloud_color_sun: Color = Color(1.0, 1.0, 1.0)
@export var cloud_color_gloom: Color = Color(0.36, 0.38, 0.47)
## How solid the rainbow is when the sun is out and it is raining. 0 turns it off.
@export_range(0.0, 1.0, 0.01) var rainbow_strength: float = 0.6
## How far past the end of the block the rainbow stands, and how big it is.
@export_range(10.0, 300.0, 1.0, "suffix:m") var rainbow_distance: float = 70.0
@export_range(10.0, 200.0, 1.0, "suffix:m") var rainbow_radius: float = 55.0
## How thickly the sun glints off the water in a sun shower.
@export_range(0.0, 1.0, 0.01) var water_sparkle: float = 0.6
## Storm strength above which lightning starts.
@export_range(0.0, 1.01, 0.01) var lightning_storm: float = 0.75
## Typical wait between lightning flashes.
@export_range(2.0, 120.0, 0.5, "suffix:s") var lightning_gap: float = 14.0
## How bright a lightning flash is. 0 turns lightning off.
@export_range(0.0, 10.0, 0.05) var lightning_brightness: float = 1.0

## Brightness of the whole picture on the Compatibility renderer (phones, old
## graphics cards), which lights shiny things brighter than Forward+ does.
@export_range(0.2, 1.5, 0.01) var compatibility_exposure: float = 0.62

@export_group("Street scenery")
## Colours the houses are painted.
@export var house_colors: PackedColorArray = PackedColorArray([
	Color(0.93, 0.47, 0.36), Color(0.98, 0.8, 0.42), Color(0.45, 0.72, 0.78),
	Color(0.9, 0.86, 0.76), Color(0.62, 0.78, 0.5), Color(0.8, 0.58, 0.78),
])
## How far back from the sidewalk the houses stand.
@export_range(0.0, 20.0, 0.5, "suffix:m") var house_setback: float = 6.0
## Colour of window glass.
@export var window_color: Color = Color(0.5, 0.72, 0.88)
## Colour of a window with a lamp on inside.
@export var window_lit_color: Color = Color(1.0, 0.82, 0.45)
## Share of windows with a lamp on.
@export_range(0.0, 1.0, 0.01) var window_lit_share: float = 0.25
## Flowers along the edge of each lawn.
@export_range(0, 600, 1) var flower_count: int = 110
## Distance along the gutter of the first streetlamp.
@export_range(0.0, 40.0, 0.5, "suffix:m") var lamp_first_distance: float = 6.0
## Distance from one streetlamp to the next.
@export_range(4.0, 60.0, 0.5, "suffix:m") var lamp_spacing: float = 11.0
## Height of the lamp above the sidewalk.
@export_range(1.5, 8.0, 0.1, "suffix:m") var lamp_height: float = 6.0
## How far the lamp's arm reaches out over the gutter.
@export_range(0.2, 3.0, 0.05, "suffix:m") var lamp_arm: float = 2.2
## Whether the streetlamps are on. Off by day. A night level would turn them on.
@export var lamps_lit: bool = false
## Colour of the lamplight.
@export var lamp_color: Color = Color(1.0, 0.62, 0.28)
## Brightness of the lamplight.
@export_range(0.0, 40.0, 0.1) var lamp_energy: float = 9.0
## Half-angle of the cone of lamplight.
@export_range(10.0, 85.0, 1.0, "suffix:deg") var lamp_cone: float = 58.0
## How often the lamp with the bad bulb dips, in dips per second. 0 keeps it steady.
@export_range(0.0, 5.0, 0.05) var lamp_flicker: float = 0.5

@export_group("Frogs")
## Distance along the gutter where each frog sits on the curb. The scene has one frog for each of the first three entries.
@export var frog_distances: PackedFloat32Array = PackedFloat32Array([7.5, 19.5, 28.0])
## How close the boat gets before a frog jumps in ahead of it.
@export_range(0.2, 5.0, 0.05, "suffix:m") var frog_notice: float = 1.1
## How long a hop takes.
@export_range(0.1, 2.0, 0.05, "suffix:s") var frog_hop_time: float = 0.5
## How high a hop goes.
@export_range(0.02, 1.0, 0.01, "suffix:m") var frog_hop_height: float = 0.16
## How long a frog rides the current before climbing out.
@export_range(0.2, 10.0, 0.1, "suffix:s") var frog_swim_time: float = 1.8
## How long a frog sits still before it will jump again.
@export_range(0.0, 60.0, 0.5, "suffix:s") var frog_rest: float = 5.0

@export_group("Water level and current")
## Water depth over the deepest line of the gutter in a drizzle.
@export_range(0.0, 0.1, 0.001, "suffix:m") var depth_drizzle: float = 0.005
## Water depth over the deepest line of the gutter in a downpour.
@export_range(0.02, 0.3, 0.001, "suffix:m") var depth_downpour: float = 0.085
## Roughness of the gutter in Manning's formula, which gives the current its
## speed from the depth of the water and the slope of the street. 0.016 is
## broom-finished concrete. Higher is rougher and slower.
@export_range(0.008, 0.06, 0.001) var manning_roughness: float = 0.016
## Speed of the water at the surface, where boats ride, as a multiple of Manning's speed.
@export_range(0.5, 1.5, 0.01) var surface_speed: float = 1.0
## The street is never treated as flatter than this, so water always drains.
@export_range(0.0005, 0.02, 0.0005) var slope_floor: float = 0.003
## How quickly the current slows toward the shallow edges.
## 0 is the same speed everywhere, 1 is proportional to depth.
@export_range(0.0, 2.0, 0.01) var depth_speed_exponent: float = 0.667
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

## Open flow never runs thinner than this, however many cracks drink from it.
@export_range(0.0, 0.02, 0.0005, "suffix:m") var depth_floor: float = 0.003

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
@export_range(0.05, 1.0, 0.01, "suffix:m") var facet_length: float = 0.08
## Width of each facet across the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var facet_width: float = 0.05
## How uneven the facets are. 0 is a neat grid.
@export_range(0.0, 0.45, 0.01) var facet_jitter: float = 0.0
## How strongly facets are pushed lighter or darker by their tilt.
@export_range(0.0, 1.0, 0.01) var facet_contrast: float = 0.5
## Colour of deep water.
@export var water_deep_color: Color = Color(0.06, 0.47, 0.55)
## Colour of shallow water.
@export var water_shallow_color: Color = Color(0.36, 0.82, 0.8)
## Colour of foam and streaks.
@export var foam_color: Color = Color(0.95, 0.98, 0.97)
## Depth at which the water reaches its deep colour.
@export_range(0.01, 0.3, 0.005, "suffix:m") var water_deep_depth: float = 0.05
## How see-through deep water is. 1 is solid.
@export_range(0.0, 1.0, 0.01) var water_opacity_deep: float = 0.88
## How see-through shallow water is.
@export_range(0.0, 1.0, 0.01) var water_opacity_shallow: float = 0.42
## Water shallower than this shows as a foam line along the shore.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var shore_foam_depth: float = 0.005
## How much of the surface carries foam streaks, from none to crowded.
@export_range(0.0, 1.0, 0.01) var streak_amount: float = 0.2
## Length of a foam streak.
@export_range(0.05, 2.0, 0.01, "suffix:m") var streak_length: float = 0.11
## Width of a foam streak.
@export_range(0.01, 0.3, 0.005, "suffix:m") var streak_width: float = 0.016
## How solid the foam streaks are.
@export_range(0.0, 1.0, 0.01) var streak_strength: float = 0.0
## How readily rough water turns white. Lower shows more white water.
@export_range(0.1, 4.0, 0.05) var white_water_threshold: float = 0.9
## How glossy the water is. Lower is shinier.
@export_range(0.02, 1.0, 0.01) var water_roughness: float = 0.06
## 1 is smooth, glossy, see-through water (the diorama look). 0 is flat-shaded
## chunky facets (the low-poly look): for that also raise facet_length,
## facet_width, facet_jitter, streak_strength and the two opacities.
@export_range(0.0, 1.0, 1.0) var water_glassy: float = 1.0
## How lively the small ripples that catch the light are, on glassy water.
@export_range(0.0, 2.0, 0.05) var water_ripple_detail: float = 0.6

@export_group("Floating")
## Weight of a cubic metre of water.
@export_range(500.0, 1500.0, 1.0, "suffix:kg/m³") var water_density: float = 1000.0
## How hard the water drags a hull toward the current: the drag coefficient
## on the hull's footprint. Drag grows with the square of the slip.
@export_range(0.0, 2.0, 0.005) var water_drag: float = 0.1
## A little extra drag at low speed, so a slow hull settles into the current and does not coast for ever.
@export_range(0.0, 0.2, 0.0005, "suffix:m/s") var water_drag_slow: float = 0.004
## How quickly a hull's whole bottom gets wet as it settles in. At 8, an eighth of the hull under water is enough for full drag.
@export_range(1.0, 30.0, 0.5) var wet_bottom_share: float = 8.0
## How hard the water damps bobbing up and down.
@export_range(0.0, 5.0, 0.01, "suffix:m/s") var heave_damping: float = 0.5
## How much the current's drag tips a hull over, as well as turning it.
## 0 only turns it, 1 is full physical tipping (things roll over at launch).
@export_range(0.0, 1.0, 0.01) var drag_tipping: float = 0.25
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
@export_range(0.03, 0.4, 0.005, "suffix:m") var leaf_dam_height: float = 0.11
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

@export_group("Gravel")
## Distance along the gutter to the middle of the gravel bar.
@export_range(0.0, 200.0, 0.1, "suffix:m") var gravel_distance: float = 5.5
## Length of the gravel bar.
@export_range(0.5, 6.0, 0.1, "suffix:m") var gravel_length: float = 1.6
## How far the bar stands above the gutter bed. A boat grounds on it in water thinner than this plus its draft.
@export_range(0.0, 0.05, 0.001, "suffix:m") var gravel_height: float = 0.011
## Number of stones drawn.
@export_range(0, 600, 1) var gravel_stones: int = 170
## How much faster the water runs over the bar.
@export_range(0.5, 2.5, 0.01) var gravel_speed: float = 1.15
## How rough the water is over and just below the bar.
@export_range(0.0, 4.0, 0.05) var gravel_roughness: float = 1.1

@export_group("Cracks")
## Distance along the gutter of each crack. The scene has one crack for each of the first two entries.
@export var crack_distances: PackedFloat32Array = PackedFloat32Array([9.0, 26.5])
## Height of the heaved lip a boat has to get over.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var crack_lip: float = 0.006
## Depth of water each crack drinks from the gutter below it.
@export_range(0.0, 0.02, 0.0005, "suffix:m") var crack_leak: float = 0.0025
## How rough the water is just below a crack.
@export_range(0.0, 4.0, 0.05) var crack_roughness: float = 0.5
## How far out from the curb the crack is drawn.
@export_range(0.3, 4.0, 0.05, "suffix:m") var crack_reach: float = 1.7

@export_group("Pothole")
## Distance along the gutter to the middle of the pothole.
@export_range(0.0, 200.0, 0.1, "suffix:m") var pothole_distance: float = 18.0
## Distance from the curb to the middle of the pothole.
@export_range(0.1, 2.0, 0.01, "suffix:m") var pothole_offset: float = 0.36
## Length of the pothole along the gutter.
@export_range(0.2, 3.0, 0.05, "suffix:m") var pothole_length: float = 1.2
## Width of the pothole across the gutter. Keep it clear of the curb.
@export_range(0.2, 2.0, 0.01, "suffix:m") var pothole_width: float = 0.5
## Depth of the pothole.
@export_range(0.005, 0.2, 0.005, "suffix:m") var pothole_depth: float = 0.05
## Current speed inside the pothole, as a share of open flow.
@export_range(0.0, 1.0, 0.01) var pothole_slack: float = 0.2
## How strongly the pool turns on itself.
@export_range(0.0, 1.5, 0.01) var pothole_turn: float = 0.7
## How rough the water is where it climbs out of the pothole.
@export_range(0.0, 4.0, 0.05) var pothole_boil: float = 1.2

@export_group("Hose and curb pipe")
## Distance along the gutter of the garden hose.
@export_range(0.0, 200.0, 0.1, "suffix:m") var hose_distance: float = 15.0
## Depth the hose adds to the gutter below it, whatever the weather.
@export_range(0.0, 0.05, 0.0005, "suffix:m") var hose_depth: float = 0.01
## Distance along the gutter of the pipe through the curb.
@export_range(0.0, 200.0, 0.1, "suffix:m") var pipe_distance: float = 23.6
## Depth the pipe adds to the gutter below it in a downpour. It falls off with the storm.
@export_range(0.0, 0.08, 0.0005, "suffix:m") var pipe_depth: float = 0.015
## How far out from the curb the pipe throws its water in a downpour.
@export_range(0.05, 1.5, 0.01, "suffix:m") var inflow_throw: float = 0.42
## How hard the landing water shoves the current out from the curb, as a share of its speed.
@export_range(0.0, 2.0, 0.01) var inflow_push: float = 0.55
## How rough the water is where the stream lands.
@export_range(0.0, 4.0, 0.05) var inflow_roughness: float = 1.3

@export_group("Whirlpool")
## Distance along the gutter to the middle of the whirlpool.
@export_range(0.0, 200.0, 0.1, "suffix:m") var whirlpool_distance: float = 33.5
## Distance from the curb to the middle of the whirlpool.
@export_range(0.0, 2.0, 0.01, "suffix:m") var whirlpool_offset: float = 0.5
## Radius of the whirlpool.
@export_range(0.1, 1.5, 0.01, "suffix:m") var whirlpool_radius: float = 0.55
## How hard it turns, as a share of the current's speed at its rim.
@export_range(0.0, 3.0, 0.01) var whirlpool_spin: float = 1.0
## How hard it draws toward its middle.
@export_range(0.0, 2.0, 0.01) var whirlpool_pull: float = 0.35
## Share of the current that carries on straight through the middle in a downpour. The rest goes down the grate.
@export_range(0.0, 1.0, 0.01) var whirlpool_through: float = 0.35
## How much of its strength the whirlpool keeps in a drizzle.
@export_range(0.0, 1.0, 0.01) var whirlpool_calm: float = 0.55
## How far the surface dips in the middle, as a share of the depth.
@export_range(0.0, 0.9, 0.01) var whirlpool_dimple: float = 0.4

@export_group("Debris")
## The most pieces of junk afloat at once.
@export_range(0, 40, 1) var debris_limit: int = 10
## Pieces already lying in the gutter when the day starts.
@export_range(0, 40, 1) var debris_start_count: int = 4
## Typical wait between new pieces in a drizzle.
@export_range(0.5, 120.0, 0.5, "suffix:s") var debris_gap_drizzle: float = 20.0
## Typical wait between new pieces in a downpour.
@export_range(0.5, 120.0, 0.5, "suffix:s") var debris_gap_downpour: float = 4.0
## Share of new pieces that slide in off the road ahead of the boat, not from the top of the block.
@export_range(0.0, 1.0, 0.01) var debris_side_share: float = 0.45
## Storm strength above which pieces start sliding in off the road.
@export_range(0.0, 1.0, 0.01) var debris_side_storm: float = 0.3
## Share of new pieces that are rubber ducks.
@export_range(0.0, 1.0, 0.01) var duck_share: float = 0.1
## Nearest a piece slides in ahead of the boat.
@export_range(1.0, 30.0, 0.5, "suffix:m") var debris_ahead_min: float = 5.0
## Farthest a piece slides in ahead of the boat.
@export_range(1.0, 30.0, 0.5, "suffix:m") var debris_ahead_max: float = 9.0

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

@export_group("Kid")
## How far from the camera the kid can reach, to blow or to set a rock down.
@export_range(0.5, 10.0, 0.1, "suffix:m") var kid_reach: float = 1.6

@export_group("Breath")
## Speed of the air where a breath starts. Pursed lips manage about 4 m/s at arm's length.
@export_range(0.5, 12.0, 0.1, "suffix:m/s") var breath_speed: float = 4.0
## Half the width of the breath where it starts.
@export_range(0.02, 0.5, 0.005, "suffix:m") var breath_radius: float = 0.07
## How far a breath carries before it is spent.
@export_range(0.1, 3.0, 0.05, "suffix:m") var breath_length: float = 0.8
## How quickly a breath widens: metres wider for each metre it travels.
@export_range(0.0, 1.0, 0.01) var breath_spread: float = 0.22
## How long one lungful lasts.
@export_range(0.5, 20.0, 0.1, "suffix:s") var breath_lungs: float = 3.0
## How long empty lungs take to fill again.
@export_range(0.2, 20.0, 0.1, "suffix:s") var breath_refill: float = 2.0
## How far the pointer must be dragged before it counts as blowing and not a click.
@export_range(0.01, 0.3, 0.005, "suffix:m") var breath_min_stroke: float = 0.05
## Time between the ripples a breath raises on the water.
@export_range(0.03, 1.0, 0.01, "suffix:s") var breath_ripple_gap: float = 0.14
## Weight of a cubic metre of air.
@export_range(0.5, 2.0, 0.01, "suffix:kg/m³") var air_density: float = 1.2
## How hard moving air drags on what stands above the water: the drag coefficient on the side it shows.
@export_range(0.0, 3.0, 0.05) var air_drag: float = 1.2
## How far above its middle the air pushes a hull, in float depths. Higher heels it over more.
@export_range(0.0, 2.0, 0.05) var wind_heel: float = 0.4

@export_group("Rocks")
## How many rocks the kid has to set down.
@export_range(0, 20, 1) var rock_count: int = 5
## Half the width of a rock.
@export_range(0.02, 0.2, 0.005, "suffix:m") var rock_radius: float = 0.05
## Rocks can be set down this far out from the curb.
@export_range(0.2, 2.0, 0.05, "suffix:m") var rock_place_width: float = 0.75
## How far ahead of a rock the water starts to part.
@export_range(0.1, 2.0, 0.05, "suffix:m") var rock_reach: float = 0.5
## Length of the wake behind a rock.
@export_range(0.1, 3.0, 0.05, "suffix:m") var rock_wake: float = 0.7
## How slack the wake is. 0 flows as if the rock were not there, 1 is dead water.
@export_range(0.0, 1.0, 0.01) var rock_slack: float = 0.8
## How much faster the water runs down a rock's flanks.
@export_range(0.0, 1.0, 0.01) var rock_squeeze: float = 0.25
## How hard a rock turns the water aside, as a share of the current's speed.
@export_range(0.0, 2.0, 0.01) var rock_turn: float = 0.6
## How far to each side a rock turns the water.
@export_range(0.05, 1.0, 0.01, "suffix:m") var rock_spread: float = 0.3
## Extra chop in a rock's wake.
@export_range(0.0, 4.0, 0.05) var rock_roughness: float = 0.8
## How much the water piles up in front of a rock, as a share of its depth.
@export_range(0.0, 0.5, 0.01) var rock_backup: float = 0.08

@export_group("Splashes and ripples")
## How hard a splash's ring pushes the water outward. A frog jumping in makes one.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var poke_push: float = 2.4
## Height of a poke's ring.
@export_range(0.0, 0.05, 0.001, "suffix:m") var poke_height: float = 0.012
## How fast a poke's ring spreads.
@export_range(0.1, 5.0, 0.05, "suffix:m/s") var poke_ring_speed: float = 0.9
## Thickness of a poke's ring.
@export_range(0.01, 0.5, 0.005, "suffix:m") var poke_ring_thickness: float = 0.08
## How long a poke's ring lasts.
@export_range(0.1, 3.0, 0.05, "suffix:s") var poke_life: float = 0.7
## How hard each ripple raised by a breath pushes the water along.
@export_range(0.0, 10.0, 0.05, "suffix:m/s") var wave_push: float = 0.2
## Height of a breath's ripples.
@export_range(0.0, 0.05, 0.0005, "suffix:m") var wave_height: float = 0.003
## How fast a breath's ripples travel.
@export_range(0.1, 5.0, 0.05, "suffix:m/s") var wave_speed: float = 1.1
## Thickness of a ripple's crest.
@export_range(0.01, 0.5, 0.005, "suffix:m") var wave_thickness: float = 0.035
## Half the length of a ripple's front.
@export_range(0.05, 1.0, 0.01, "suffix:m") var wave_half_length: float = 0.1
## How long a ripple lasts.
@export_range(0.1, 3.0, 0.05, "suffix:s") var wave_life: float = 0.6
## Splashes and ripples reach full strength in water at least this deep.
@export_range(0.005, 0.1, 0.001, "suffix:m") var pulse_full_depth: float = 0.02

@export_group("Sogginess")
## How much heavier a hull is when soaked through, as a share of its dry weight.
@export_range(0.0, 5.0, 0.05) var soggy_weight_gain: float = 1.5
## How many times faster a hull soaks when the waves are as tall as its sides.
@export_range(0.0, 50.0, 0.5) var splash_soak_boost: float = 4.5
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
@export_range(0.05, 0.5, 0.005, "suffix:m") var paper_boat_length: float = 0.15
## Width of the paper boat at the middle.
@export_range(0.03, 0.3, 0.005, "suffix:m") var paper_boat_beam: float = 0.065
## Height of the paper boat's sides.
@export_range(0.01, 0.1, 0.001, "suffix:m") var paper_boat_side_height: float = 0.026

@export_group("Launch")
## Distance from the top of the block where a boat is dropped in.
@export_range(0.0, 10.0, 0.1, "suffix:m") var launch_distance: float = 1.0
## Height above the water the boat is dropped from.
@export_range(0.0, 1.0, 0.01, "suffix:m") var launch_drop_height: float = 0.06

@export_group("Camera")
## Camera height above the gutter.
@export_range(0.1, 3.0, 0.01, "suffix:m") var camera_height: float = 0.24
## How far out from the curb, on the road, the camera runs.
@export_range(0.5, 6.0, 0.01, "suffix:m") var camera_side_distance: float = 0.45
## How far upstream of the boat the camera runs.
@export_range(-3.0, 3.0, 0.01, "suffix:m") var camera_trail_distance: float = 0.5
## How far downstream of the boat the camera looks.
@export_range(0.0, 4.0, 0.01, "suffix:m") var camera_look_ahead: float = 0.32
## Top speed of the camera, a kid's running pace.
@export_range(0.5, 8.0, 0.05, "suffix:m/s") var camera_run_speed: float = 3.2
## How eagerly the camera closes the gap to the boat.
@export_range(0.1, 10.0, 0.1) var camera_catch_up: float = 6.0
## How quickly the camera's aim settles on the boat.
@export_range(0.5, 20.0, 0.1) var camera_aim_smoothing: float = 6.0
## Vertical field of view.
@export_range(20.0, 100.0, 0.5, "suffix:deg") var camera_fov: float = 42.0
## Things nearer than this are soft, out of focus. 0 turns it off. Forward+ only.
@export_range(0.0, 2.0, 0.01, "suffix:m") var camera_blur_near: float = 0.3
## Things farther than this start to go out of focus. 0 turns it off. Forward+ only.
@export_range(0.0, 50.0, 0.1, "suffix:m") var camera_blur_far: float = 2.2
## How far past that until they are fully out of focus.
@export_range(0.1, 50.0, 0.1, "suffix:m") var camera_blur_far_fade: float = 5.0
## How strong the blur is. It is what makes the street look like a tiny model.
@export_range(0.0, 1.0, 0.005) var camera_blur_amount: float = 0.07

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
## A fallen twig. Light, low in the water, long enough to jam.
@export var twig: BoatMaterial
## A lost rubber ball. Heavy for its size, rides high, rolls and bounces.
@export var rubber_ball: BoatMaterial
## An empty drink can. Light and tippy.
@export var soda_can: BoatMaterial
## A paper cup. Almost weightless, shoved about by everything.
@export var paper_cup: BoatMaterial
## A rubber duck. Bobs upright whatever happens to it.
@export var rubber_duck: BoatMaterial


## How much the sun is out at this storm strength, from 0 (gone) to 1 (a sun shower).
func sunshine(storm_strength: float) -> float:
	return 1.0 - smoothstep(sun_out_below, sun_gone_above, storm_strength)
