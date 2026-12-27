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
@export_range(1.0, 16.0, 0.1, "suffix:m") var road_width: float = 6.6
## A dashed line is painted down the middle of the road, if the road is wide enough for two cars.
@export var road_line: bool = true
@export var road_line_color: Color = Color(0.86, 0.72, 0.2)
## How long each dash is, the gap between dashes, and how wide the paint is.
@export_range(0.5, 10.0, 0.1, "suffix:m") var road_line_dash: float = 3.0
@export_range(0.5, 20.0, 0.1, "suffix:m") var road_line_gap: float = 6.0
@export_range(0.03, 0.4, 0.01, "suffix:m") var road_line_width: float = 0.11
## How steeply the sidewalk tips toward the street.
@export_range(0.0, 0.1, 0.005) var sidewalk_slope: float = 0.02
## Width of sidewalk built behind the curb.
@export_range(0.2, 4.0, 0.05, "suffix:m") var sidewalk_width: float = 1.6
## What the curb, the gutter pan and the sidewalk are made of: a folder of photographs in art/textures.
## "granular_concrete" is poured concrete. "granite_tile_04" is cut stone.
@export var curb_stone: String = "granular_concrete"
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

## How strong this street's weather is against the storm's own curve. 0 is
## a dry day: no rain, no runoff off the road, a clear sky. 1 is the storm
## as drawn.
@export_range(0.0, 2.0, 0.05) var storm_strength: float = 1.0
## How far the rain swings between squalls and lulls, as a share of the storm. 0 is the plain curve.
@export_range(0.0, 1.0, 0.05) var storm_squalls: float = 0.75
## About how long from one squall to the next.
@export_range(5.0, 120.0, 1.0, "suffix:s") var storm_squall_gap: float = 26.0
## How much heavier or lighter one day's storm can be than another's.
@export_range(0.0, 0.5, 0.01) var storm_luck: float = 0.15
## The chances of each kind of day: steady rain, squalls, a thunderstorm.
@export var storm_kinds: PackedFloat32Array = PackedFloat32Array([1.0, 1.5, 1.2])
@export_group("Rain")
## Number of rain streaks in the air in a downpour.
@export_range(100, 20000, 50) var rain_drops: int = 5200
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
## How far the wind leans the rain over. 1 is true to life for heavy rain.
## More makes the wind easier to see.
@export_range(0.0, 4.0, 0.05) var rain_lean: float = 1.8
## Length of a rain streak.
@export_range(0.02, 2.0, 0.01, "suffix:m") var rain_streak_length: float = 0.22
## Width of a rain streak.
@export_range(0.001, 0.1, 0.001, "suffix:m") var rain_streak_width: float = 0.0025
## Colour of the rain. Alpha is how solid each streak is.
@export var rain_color: Color = Color(0.86, 0.89, 0.93, 0.3)
## How thickly raindrops speckle the water in a downpour.
@export_range(0.0, 1.0, 0.01) var rain_speckle: float = 0.5

@export_group("Daylight")
## Below this storm strength the sun is fully out: a sun shower.
@export_range(0.0, 1.0, 0.01) var sun_out_below: float = 0.2
## Above this storm strength the sun is gone behind the clouds.
@export_range(0.0, 1.0, 0.01) var sun_gone_above: float = 0.62
## Sky overhead in a sun shower, and at the height of the storm.
@export var sky_top_sun: Color = Color(0.3, 0.47, 0.72)
@export var sky_top_gloom: Color = Color(0.36, 0.38, 0.43)
## Sky at the horizon in a sun shower, and at the height of the storm.
@export var sky_horizon_sun: Color = Color(0.93, 0.88, 0.74)
@export var sky_horizon_gloom: Color = Color(0.66, 0.67, 0.7)
## Colour and strength of the sun in a sun shower.
@export var sun_color_sun: Color = Color(1.0, 0.92, 0.74)
@export_range(0.0, 4.0, 0.05) var sun_energy_sun: float = 1.5
## Colour and strength of the daylight that gets through the storm clouds.
@export var sun_color_gloom: Color = Color(0.74, 0.8, 0.92)
@export_range(0.0, 4.0, 0.05) var sun_energy_gloom: float = 0.45
## Colour and strength of the light in the shade in a sun shower.
@export var ambient_color_sun: Color = Color(0.68, 0.7, 0.8)
@export_range(0.0, 4.0, 0.05) var ambient_energy_sun: float = 1.25
## Colour and strength of the light in the shade at the height of the storm.
@export var ambient_color_gloom: Color = Color(0.62, 0.65, 0.71)
@export_range(0.0, 4.0, 0.05) var ambient_energy_gloom: float = 0.9
## How hazy the air is in a sun shower, and at the height of the storm.
@export_range(0.0, 0.1, 0.0005) var fog_density_sun: float = 0.002
@export_range(0.0, 0.1, 0.0005) var fog_density_gloom: float = 0.014
## Number of heap clouds.
@export_range(0, 60, 1) var cloud_count: int = 28
## Width of the patch of sky the heap clouds drift across, and how close to
## the middle of the block any of them comes.
@export_range(40.0, 400.0, 5.0, "suffix:m") var cloud_spread: float = 330.0
@export_range(0.0, 200.0, 5.0, "suffix:m") var cloud_near: float = 85.0
## How fast they drift in light rain. In a downpour they scud over twice as fast.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var cloud_speed: float = 1.2
## How much they swell at the height of the storm.
@export_range(1.0, 3.0, 0.05) var cloud_swell: float = 1.3
## How big a heap cloud is (half its width) and how high its base is.
@export_range(2.0, 40.0, 0.5, "suffix:m") var cloud_size: float = 24.0
@export_range(10.0, 100.0, 1.0, "suffix:m") var cloud_height: float = 24.0
## How many soft puffs blur the outline of each heap cloud. They are the
## dear part of a cloud to draw; 0 leaves the clouds hard edged.
@export_range(0, 600, 10) var cloud_fuzz: int = 160
## How solid each of those puffs is.
@export_range(0.0, 1.0, 0.01) var cloud_fuzz_thickness: float = 0.3
## How much of the sky the high layer of cloud covers in a sun shower, and
## at the height of the storm.
@export_range(0.0, 1.0, 0.01) var cloud_cover_sun: float = 0.35
@export_range(0.0, 1.0, 0.01) var cloud_cover_gloom: float = 1.0
## How high up that layer is, and how big its patches of cloud are.
@export_range(50.0, 2000.0, 10.0, "suffix:m") var cloud_layer_height: float = 350.0
@export_range(100.0, 5000.0, 10.0, "suffix:m") var cloud_patch_size: float = 900.0
## How often the sky that the water and the wet road mirror is redrawn, so
## that the clouds in it move. Longer is cheaper.
@export_range(0.02, 5.0, 0.01, "suffix:s") var sky_refresh: float = 0.25
## Colour of the clouds in a sun shower, and at the height of the storm.
@export var cloud_color_sun: Color = Color(1.0, 1.0, 1.0)
@export var cloud_color_gloom: Color = Color(0.62, 0.64, 0.68)
## Colour of their undersides, where the least light gets through.
@export var cloud_belly_sun: Color = Color(0.56, 0.6, 0.7)
@export var cloud_belly_gloom: Color = Color(0.31, 0.33, 0.38)
## How solid the rainbow is when the sun is out and it is raining. 0 turns it off.
@export_range(0.0, 1.0, 0.01) var rainbow_strength: float = 0.6
## How far past the end of the block the rainbow stands, and how big it is.
@export_range(10.0, 300.0, 1.0, "suffix:m") var rainbow_distance: float = 70.0
@export_range(10.0, 200.0, 1.0, "suffix:m") var rainbow_radius: float = 55.0
## Storm strength above which lightning starts.
@export_range(0.0, 1.01, 0.01) var lightning_storm: float = 0.55
## Typical wait between lightning flashes.
@export_range(2.0, 120.0, 0.5, "suffix:s") var lightning_gap: float = 12.0
## The nearest and the furthest a strike can be. Thunder takes about three seconds a kilometer to arrive.
@export_range(0.1, 5.0, 0.05, "suffix:km") var lightning_nearest: float = 0.4
@export_range(1.0, 20.0, 0.5, "suffix:km") var lightning_farthest: float = 7.0
## How many strikes show a bolt. The rest light the clouds from inside.
@export_range(0.0, 1.0, 0.05) var lightning_forks: float = 0.7
## How bright a lightning flash is. 0 turns lightning off.
@export_range(0.0, 10.0, 0.05) var lightning_brightness: float = 2.5

## Brightness of the whole picture on the Compatibility renderer (phones, old
## graphics cards), which lights shiny things brighter than Forward+ does.
@export_range(0.2, 1.5, 0.01) var compatibility_exposure: float = 0.62

@export_group("Club")
## How many different gutters have to be sailed to their end before you can
## make your own. Any of the club's gutters count.
@export_range(1, 40, 1) var gutters_for_maker: int = 10
@export_group("Street scenery")
## The picture of far-off trees and roofs that stands round the street, a
## file in art/backdrops without its ending. Empty for none.
@export var backdrop: String = "suburb_rain"
## How far away it stands, and how tall it is.
@export_range(30.0, 400.0, 5.0, "suffix:m") var backdrop_distance: float = 95.0
@export_range(5.0, 120.0, 1.0, "suffix:m") var backdrop_height: float = 32.0
## Its colour is multiplied by this: dark blue after dark.
@export var backdrop_tint: Color = Color(1.0, 1.0, 1.0)
## How far up the picture, from 0 at its foot to 1 at its top, it starts to fade into the sky, and where it is gone.
@export_range(0.0, 1.0, 0.01) var backdrop_fade_from: float = 0.42
@export_range(0.0, 1.0, 0.01) var backdrop_fade_to: float = 0.6
## Somebody is washing a car on a driveway where the hose is.
@export var car_wash: bool = false
## Somebody is draining a pool on the lawn where the curb pipe is.
@export var pool: bool = false
## What stands along this street. "houses" is a row of painted houses
## behind lawns. "alley" is brick walls and board fences hard up against
## narrow sidewalks, with bins put out and the backs of houses over the
## top. "park" is trees, hedges and benches on wide lawns, and no houses.
## "city" is brick buildings shoulder to shoulder at the back of the
## sidewalk, parked cars and parking meters. "country" is a lane between
## rail fences, with fields, hay bales and a barn. "mountain" is pines,
## boulders, a guard rail and a log cabin. "roman" is an old Roman town.
@export_enum("houses", "alley", "park", "city", "country", "mountain", "roman", "backyard", "woods", "desert") var setting: String = "houses"
## City: how much of the far curb has a car parked at it.
@export_range(0.0, 1.0, 0.05) var parked_share: float = 0.6
## Country and mountain: how many hay bales or boulders lie about for every ten metres of street.
@export_range(0.0, 10.0, 0.1) var strewn_per_ten: float = 1.6
## How steeply the ground climbs away from the street behind the near sidewalk (the curb the water
## runs along) and behind the far one. A minus number falls away. A mountainside is 0.3 or so.
@export_range(-0.6, 0.8, 0.01) var lawn_slope_near: float = 0.06
@export_range(-0.6, 0.8, 0.01) var lawn_slope_far: float = 0.06
## Cars come up the far lane too, if the road is wide enough for two. They are only to look at.
@export var far_traffic: bool = true
## How wide the lawn behind each sidewalk is.
@export_range(0.0, 30.0, 0.5, "suffix:m") var lawn_width: float = 7.0
## In a park, about how far apart the trees stand, and the benches.
@export_range(2.0, 40.0, 0.5, "suffix:m") var tree_spacing: float = 7.0
@export_range(4.0, 80.0, 1.0, "suffix:m") var bench_spacing: float = 18.0
## In an alley, how many bins are out.
@export_range(0, 40, 1) var bin_count: int = 7
## The share of the alley's bins that the wind has put on their sides.
@export_range(0.0, 1.0, 0.05) var bins_tipped: float = 0.3
## Colours the houses are painted.
@export var house_colors: PackedColorArray = PackedColorArray([
	Color(0.65, 0.49, 0.45), Color(0.75, 0.68, 0.55), Color(0.51, 0.61, 0.63), Color(0.78, 0.76, 0.73), Color(0.57, 0.62, 0.52), Color(0.68, 0.6, 0.67),
])
## How far back from the sidewalk the houses stand.
@export_range(0.0, 20.0, 0.5, "suffix:m") var house_setback: float = 6.0
## How far the level ground carries on behind the lawn, under the houses and between them.
@export_range(0.0, 40.0, 0.5, "suffix:m") var yard_depth: float = 16.0
## How wide the concrete walk from the sidewalk to each front door is.
@export_range(0.5, 2.5, 0.05, "suffix:m") var walk_width: float = 1.1
## Colour of the front walks and driveways, laid over the photographed concrete.
@export var walk_color: Color = Color(1.0, 0.99, 0.96)
## Colour of window glass.
@export var window_color: Color = Color(0.3, 0.38, 0.44)
## Colour of a window with a lamp on inside.
@export var window_lit_color: Color = Color(1.0, 0.82, 0.45)
## Share of windows with a lamp on.
@export_range(0.0, 1.0, 0.01) var window_lit_share: float = 0.25
## Flowers along the edge of each lawn.
@export_range(0, 600, 1) var flower_count: int = 110
## How many tufts of long grass stand along the lawn edges. 0 for none.
@export_range(0, 6000, 10) var grass_tufts: int = 1400
## Distance along the gutter of the first streetlamp.
@export_range(0.0, 40.0, 0.5, "suffix:m") var lamp_first_distance: float = 6.0
## Distance from one streetlamp to the next.
@export_range(0.0, 60.0, 0.5, "suffix:m") var lamp_spacing: float = 11.0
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

## Use the generated models (art/models/tripo) where there is one: the
## hydrant, the rocks, the bench, the rubber duck and the passengers. Off
## shows the plainer ones built in Blender and in code, which are far
## lighter to draw. Read when the game starts.
@export var generated_models: bool = true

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
@export_range(0.2, 10.0, 0.1, "suffix:s") var frog_swim_time: float = 3.2
## How long one swimming stroke takes: legs drawn up, a kick, a glide.
@export_range(0.2, 3.0, 0.05, "suffix:s") var frog_kick_time: float = 0.8
## How fast each kick sends it through the water.
@export_range(0.0, 2.0, 0.05, "suffix:m/s") var frog_kick_speed: float = 0.5
## How long a frog sits still before it will jump again.
@export_range(0.0, 60.0, 0.5, "suffix:s") var frog_rest: float = 5.0

@export_group("Water")
## Depth over the deepest line of the gutter of the water the storm feeds in
## at the top of the block in a drizzle. Everything further down the block
## is whatever the simulation makes of it.
@export_range(0.0, 0.1, 0.001, "suffix:m") var depth_drizzle: float = 0.005
## The same in a downpour.
@export_range(0.02, 0.3, 0.001, "suffix:m") var depth_downpour: float = 0.07
## Roughness of plain gutter concrete in Manning's formula, which is how the
## bed drags on the water. 0.016 is broom-finished concrete. Higher is
## rougher and slower.
@export_range(0.008, 0.06, 0.001) var manning_roughness: float = 0.016
## The street is never treated as flatter than this, so water always drains.
@export_range(0.0005, 0.02, 0.0005) var slope_floor: float = 0.003

## How far out from the curb the water is simulated.
@export_range(0.5, 5.0, 0.05, "suffix:m") var water_reach: float = 1.75
## Strip of sidewalk behind the curb that the water can wash up onto.
@export_range(0.05, 1.0, 0.025, "suffix:m") var water_curb_margin: float = 0.25
## Nothing in the water is allowed to move faster than this. A safety net, not a tuning knob.
@export_range(2.0, 20.0, 0.5, "suffix:m/s") var water_top_speed: float = 8.0
## Rain running off the road into the gutter at the height of the storm, for each metre of street.
@export_range(0.0, 0.002, 0.00001, "suffix:m²/s") var road_runoff: float = 0.00012
## How much of fast water's energy shows up as splash, for soaking a hull.
@export_range(0.0, 0.5, 0.005) var splash_from_speed: float = 0.06
## How much a steep water surface (a jump, a fall) counts as splash.
@export_range(0.0, 3.0, 0.05) var splash_from_slope: float = 0.5

## How hard the bed churns the water into eddies that jostle whatever
## floats. 1 is what a real gutter does. 0 gives glass-smooth currents.
@export_range(0.0, 3.0, 0.05) var turbulence: float = 1.0
## How big the eddies are, across.
@export_range(0.02, 0.5, 0.005, "suffix:m") var eddy_size: float = 0.1
## How long an eddy lasts before it has turned into a different one.
@export_range(0.2, 5.0, 0.05, "suffix:s") var eddy_time: float = 1.2
## How hard a sloping water surface pushes what floats on it downhill:
## down the face of a wave, off the crest of a surge, into the trough below
## a fall. 1 is real. 0 turns it off.
@export_range(0.0, 2.0, 0.05) var surface_slope_push: float = 1.0
## The steepest surface that push takes any notice of, as a rise per metre.
@export_range(0.05, 2.0, 0.05) var surface_slope_most: float = 0.6
## Strength of hull pressure and drag feedback. Zero decouples the hulls.
@export_range(0.0, 3.0, 0.05) var hold_back: float = 1.0
## A hull that fills this share of the water's depth or more starts to dam
## it: the water has to go round, not under.
@export_range(0.3, 1.0, 0.01) var jam_from: float = 0.7
## How hard a hull sitting on the bed holds the water back. A few metres a
## second is as good as a wall in water a few centimetres deep.
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var jam_hold: float = 3.0
## How hard the wind drags on the water's surface. 1 is real, and small.
@export_range(0.0, 10.0, 0.1) var wind_on_water: float = 1.0

@export_group("Lens")
## Everything nearer than this is sharp.
@export_range(0.5, 50.0, 0.1, "suffix:m") var lens_sharp_to: float = 3.0
## How far beyond that the blur takes to build.
@export_range(0.5, 50.0, 0.1, "suffix:m") var lens_blur_over: float = 9.0
## How strong the blur of the far street is. 0 turns it off.
@export_range(0.0, 1.0, 0.01) var lens_blur: float = 0.1

@export_group("Water look")
## The colour of the water itself, where it is too deep to see the bed:
## rain off a street, a little silty.
@export var water_deep_color: Color = Color(0.2, 0.21, 0.17)
## What a thin film of water does to the colour of what is under it.
@export var water_shallow_color: Color = Color(0.86, 0.9, 0.88)
## Colour of foam and streaks.
@export var foam_color: Color = Color(0.9, 0.92, 0.9)
## How fast the water hides its bed, for each metre of depth. Higher is muddier.
@export_range(0.0, 80.0, 0.5, "suffix:/m") var water_murk: float = 16.0
## How far ripples bend what is seen through the water.
@export_range(0.0, 0.3, 0.005) var water_bending: float = 0.05
## How glossy the water is. Lower is shinier.
@export_range(0.02, 1.0, 0.01) var water_roughness: float = 0.04
## Trace opaque objects in the screen depth buffer. Disable to save GPU time.
@export var water_reflections: bool = true
## How lively the small ripples that catch the light are.
@export_range(0.0, 2.0, 0.05) var water_ripple_detail: float = 0.6
## How readily breaking water turns white.
@export_range(0.0, 3.0, 0.05) var water_foam: float = 1.0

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
## How hard the water pushes on a stick lying broadside to it, for the area
## of stick it meets. About 1 for anything blunt.
@export_range(0.0, 3.0, 0.05) var form_drag: float = 1.0
## The same for a stick meeting the water end on.
@export_range(0.0, 3.0, 0.05) var form_drag_end_on: float = 0.8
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
@export_range(0.0, 200.0, 0.1, "suffix:m") var leaf_dam_distance: float = 12.0
## How far out from the curb the dam reaches.
@export_range(0.3, 3.0, 0.05, "suffix:m") var leaf_dam_width: float = 1.3
## Height of the heap of leaves.
@export_range(0.03, 0.4, 0.005, "suffix:m") var leaf_dam_height: float = 0.11
## Thickness of the heap along the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var leaf_dam_thickness: float = 0.3
## Roughness of the heap. Leaves hold water back.
@export_range(0.01, 0.2, 0.005) var leaf_dam_manning: float = 0.08
## How long the dam takes to wash away once poked.
@export_range(0.1, 5.0, 0.1, "suffix:s") var leaf_dam_clear_time: float = 1.2
## Sustained downstream force needed to wash out a 1.3 m wide, 11 cm tall heap.
@export_range(1.0, 150.0, 1.0, "suffix:N") var leaf_dam_strength: float = 26.0

@export_group("Valley gutter")
## How bleached and worn the road is. 0 is dark new tar, 1 is old pale grey.
@export_range(0.0, 1.0, 0.05) var road_worn: float = 0.0
## How many weeds have come up along the joint between the gutter and the road.
@export_range(0, 2000, 10) var joint_weeds: int = 0
## Where there is an iron grate folded across the bottom of the gutter. Up to three.
## Each drinks some of the water going over it, so the gutter below runs thinner.
@export var folded_distances: PackedFloat32Array = PackedFloat32Array()
## How long each is down the gutter, and how far it reaches either side of the deepest line.
@export_range(0.1, 1.0, 0.01, "suffix:m") var folded_long: float = 0.3
@export_range(0.1, 0.8, 0.01, "suffix:m") var folded_half: float = 0.34
## How much of the water over a grate goes down it each second.
@export_range(0.0, 20.0, 0.1, "suffix:/s") var folded_drain: float = 1.8
## Trees on the front lawns, and a basketball hoop by a driveway.
@export var yard_trees: bool = false
@export var yard_hoop: bool = false

@export_group("Stream")
## On for a stream that only runs when it rains, in place of a gutter and a
## road. The curb and road numbers then shape its banks: channel_offset is
## where its deepest line is, pan_width the far edge of its bed, curb_height
## how high the near bank is and road_width where the far bank ends.
@export var stream_bed: bool = false
## Photographs the bed and the banks are made from (folders in art/textures), and their colours.
@export var stream_floor: String = "ganges_river_pebbles"
@export var stream_bank: String = "forrest_ground_01"
@export var stream_floor_color: Color = Color(1.0, 1.0, 1.0)
@export var stream_bank_color: Color = Color(1.0, 1.0, 1.0)
## How high the far bank is.
@export_range(0.02, 1.0, 0.01, "suffix:m") var far_bank_height: float = 0.12
## How far each bank takes to climb from the water's edge to its top.
@export_range(0.1, 2.0, 0.05, "suffix:m") var bank_run: float = 0.6
## How lumpy the bed is, and the ground above the banks.
@export_range(0.0, 0.1, 0.001, "suffix:m") var bed_lumps: float = 0.012
@export_range(0.0, 0.5, 0.01, "suffix:m") var bank_lumps: float = 0.07
## Where a bar of stones holds the water back, with a gap in it, and a pool below.
@export var pool_distances: PackedFloat32Array = PackedFloat32Array()
@export_range(0.0, 0.3, 0.005, "suffix:m") var sill_height: float = 0.05
@export_range(0.1, 1.0, 0.01, "suffix:m") var sill_gap: float = 0.36
@export_range(0.0, 0.3, 0.005, "suffix:m") var pool_depth: float = 0.07
@export_range(0.3, 4.0, 0.05, "suffix:m") var pool_length: float = 1.4
## Rocks: which models, how many for each metre of stream, how big, and how
## many of them stand out in the water rather than along its edges.
@export var stream_rocks: Array[StringName] = [&"stream_rock_a", &"stream_rock_b", &"stream_rock_c", &"stream_rock_d", &"stream_rock_e"]
@export_range(0.0, 20.0, 0.1) var rocks_per_metre: float = 5.0
@export_range(0.02, 0.5, 0.01, "suffix:m") var rock_smallest: float = 0.05
@export_range(0.02, 0.6, 0.01, "suffix:m") var rock_biggest: float = 0.2
@export_range(0.0, 1.0, 0.01) var rocks_midstream: float = 0.2
## Deals the rocks and lumps out differently.
@export var stream_seed: int = 5
## Where a fallen log lies right across from bank to bank, for the boat to pass under.
@export var log_distances: PackedFloat32Array = PackedFloat32Array()

@export_group("Roman paving")
## The road is big uneven stones with open joints, instead of tar.
@export var paving_stones: bool = false
## How big a stone is across.
@export_range(0.15, 0.8, 0.01, "suffix:m") var stone_size: float = 0.36
## How wide the joints are, and how far below the stones their floor is. The water runs in them.
@export_range(0.02, 0.15, 0.005, "suffix:m") var stone_joint: float = 0.055
@export_range(0.0, 0.1, 0.002, "suffix:m") var stone_joint_depth: float = 0.03
## How far in from its joint a stone's edge is rounded off.
@export_range(0.0, 0.2, 0.005, "suffix:m") var stone_round: float = 0.035
## How far above or below its neighbours a stone can stand. This is what makes the riffles.
@export_range(0.0, 0.05, 0.001, "suffix:m") var stone_uneven: float = 0.011
@export var stone_color: Color = Color(0.5, 0.51, 0.53)
## Ruts worn by cartwheels: how deep, how wide, how far out from the curb the first is, and how far apart the two are.
@export_range(0.0, 0.12, 0.005, "suffix:m") var rut_depth: float = 0.045
@export_range(0.05, 0.3, 0.01, "suffix:m") var rut_width: float = 0.14
@export_range(0.3, 3.0, 0.05, "suffix:m") var rut_offset: float = 0.75
@export_range(0.8, 2.5, 0.05, "suffix:m") var rut_gauge: float = 1.45
## Where rows of stepping stones cross the road. At most three. Empty for none.
@export var stepping_distances: PackedFloat32Array = PackedFloat32Array()
## The gap between one block and the next, and from the curb to the first.
@export_range(0.2, 1.0, 0.01, "suffix:m") var stepping_gap: float = 0.36
## A block: how far it reaches along the street, how wide it is across it, and how high it stands.
@export_range(0.1, 1.0, 0.01, "suffix:m") var stepping_long: float = 0.36
@export_range(0.1, 1.5, 0.01, "suffix:m") var stepping_wide: float = 0.55
@export_range(0.05, 0.4, 0.01, "suffix:m") var stepping_high: float = 0.2
@export_group("Branch, bricks and a garbage can")
## Gap between the curb and whatever is lying in the gutter (the branch, the
## bricks or the can), where the chute runs.
@export_range(0.15, 1.0, 0.01, "suffix:m") var snag_gap: float = 0.36
## Distance along the gutter where the fallen branch lies.
@export_range(0.0, 200.0, 0.1, "suffix:m") var branch_distance: float = 21.0
## How long the branch is, from its broken end to the tips of its twigs.
@export_range(0.4, 3.0, 0.05, "suffix:m") var branch_length: float = 1.2
## How thick its log end is. This is how high it stands in the water.
@export_range(0.03, 0.4, 0.01, "suffix:m") var branch_thick: float = 0.18
## How far the branch is swung round from straight across the gutter. At 90 it lies along the curb.
@export_range(0.0, 90.0, 1.0, "suffix:°") var branch_turn: float = 55.0
## Distance along the gutter where the fallen bricks lie.
@export_range(0.0, 200.0, 0.1, "suffix:m") var bricks_distance: float = 28.5
## How wide the lump of fallen brickwork is. It stands nearly as high.
@export_range(0.15, 1.0, 0.01, "suffix:m") var brick_heap_size: float = 0.42
## How many loose bricks lie round it.
@export_range(0, 12, 1) var brick_count: int = 4
## Distance along the gutter where the garbage can lies on its side.
@export_range(0.0, 200.0, 0.1, "suffix:m") var can_distance: float = 8.5
## How long the can is.
@export_range(0.3, 1.2, 0.01, "suffix:m") var can_length: float = 0.7
## Radius of the can.
@export_range(0.1, 0.5, 0.01, "suffix:m") var can_radius: float = 0.25
## How far the can is swung round from straight across the gutter.
@export_range(0.0, 90.0, 1.0, "suffix:°") var can_turn: float = 25.0

@export_group("Driveway dip")
## Distance along the gutter where the bed drops away.
@export_range(0.0, 200.0, 0.1, "suffix:m") var dip_distance: float = 30.0
## Height of the drop.
@export_range(0.0, 0.3, 0.005, "suffix:m") var dip_drop: float = 0.06
## Length of the ramp the water runs down.
@export_range(0.05, 2.0, 0.01, "suffix:m") var dip_ramp_length: float = 0.06
## Length of the gentle hump leading up to the drop.
@export_range(0.5, 15.0, 0.1, "suffix:m") var dip_approach_length: float = 5.0
## Width of the driveway that crosses the sidewalk above the drop.
@export_range(1.0, 8.0, 0.1, "suffix:m") var driveway_width: float = 3.4
## More drops like the driveway's, for a street that goes down in steps:
## where each one breaks, and how high each is.
@export var step_distances: PackedFloat32Array = PackedFloat32Array()
@export_range(0.0, 0.3, 0.005, "suffix:m") var step_drop: float = 0.07
## How far upstream of each step its hump begins.
@export_range(0.5, 15.0, 0.1, "suffix:m") var step_approach_length: float = 3.0

@export_group("Culvert")
## Where the gutter goes under a side street, and for how far. No length, no culvert.
@export_range(0.0, 120.0, 0.1, "suffix:m") var culvert_distance: float = 14.0
@export_range(0.0, 20.0, 0.1, "suffix:m") var culvert_length: float = 0.0
## How wide the box is inside, out from the curb, and how high its roof is above the gutter line.
@export_range(0.2, 1.5, 0.01, "suffix:m") var culvert_width: float = 0.5
@export_range(0.08, 0.6, 0.005, "suffix:m") var culvert_height: float = 0.2
## The view from behind the boat inside it: how far behind, and how wide the lens.
@export_range(0.1, 3.0, 0.01, "suffix:m") var culvert_trail: float = 0.55
@export_range(20.0, 100.0, 0.5, "suffix:deg") var culvert_fov: float = 62.0

@export_group("Gravel")
## Distance along the gutter to the middle of the gravel bar.
@export_range(0.0, 200.0, 0.1, "suffix:m") var gravel_distance: float = 5.5
## Length of the gravel bar.
@export_range(0.5, 6.0, 0.1, "suffix:m") var gravel_length: float = 1.6
## How far the bar stands above the gutter bed. A boat grounds on it in water thinner than this plus its draft.
@export_range(0.0, 0.05, 0.001, "suffix:m") var gravel_height: float = 0.011
## Roughness of the gravel in Manning's formula.
@export_range(0.01, 0.2, 0.005) var gravel_manning: float = 0.045
## Number of stones drawn.
@export_range(0, 600, 1) var gravel_stones: int = 170

@export_group("Cracks")
## Distance along the gutter of each crack. The scene has one crack for each of the first two entries.
@export var crack_distances: PackedFloat32Array = PackedFloat32Array([9.0, 26.5])
## Height of the heaved lip a boat has to get over.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var crack_lip: float = 0.01
## How much of the water crossing the crack it drinks each second.
@export_range(0.0, 20.0, 0.1, "suffix:/s") var crack_drain: float = 1.5
## Roughness of the broken concrete either side of a crack.
@export_range(0.01, 0.2, 0.005) var crack_manning: float = 0.035
## How pitted the broken concrete is.
@export_range(0.0, 0.02, 0.0005, "suffix:m") var crack_pitting: float = 0.008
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
## Depth of the pothole, from the road to its floor.
@export_range(0.005, 0.2, 0.005, "suffix:m") var pothole_depth: float = 0.05
## Which pothole it is. Every number makes a different outline, and every
## gutter's pothole differs anyway because where it is counts too.
@export_range(0, 9999, 1) var pothole_seed: int = 7
## How ragged its outline is: 0 is a neat oval, 0.4 is in and out by
## nearly half its width.
@export_range(0.0, 0.6, 0.01) var pothole_roughness: float = 0.3
## How much of the way in from the edge the broken wall takes before the
## floor begins. Small is a sheer wall, 1 is a dish with no floor.
@export_range(0.05, 1.0, 0.01) var pothole_wall: float = 0.3
## How lumpy the floor is, as a share of the depth.
@export_range(0.0, 0.6, 0.01) var pothole_rubble: float = 0.22
## Height of the rim of broken bits heaped round the lip on the downstream
## side. The water in the hole has to climb it to get out.
@export_range(0.0, 0.03, 0.0005, "suffix:m") var pothole_lip: float = 0.007
## How much of that rim there is on the upstream side, where less is heaped.
@export_range(0.0, 1.0, 0.01) var pothole_lip_upstream: float = 0.25
## How far out from the edge the rim reaches, as a share of the hole's half width.
@export_range(0.05, 0.4, 0.01) var pothole_lip_width: float = 0.3
## Thickness of the top layer of the road, which shows as a band round the
## top of the wall. Under it the wall is darker, then gravel and dirt.
@export_range(0.003, 0.05, 0.001, "suffix:m") var pothole_layer: float = 0.012
## Roughness of the rubble on its floor (Manning's n). It slows the water in the hole.
@export_range(0.01, 0.2, 0.005) var pothole_manning: float = 0.045
## How many loose stones lie in it and round it.
@export_range(0, 400, 1) var pothole_gravel: int = 90

@export_group("Hose and curb pipe")
## Distance along the gutter of the garden hose.
@export_range(0.0, 200.0, 0.1, "suffix:m") var hose_distance: float = 15.0
## Distance along the gutter of the pipe through the curb.
@export_range(0.0, 200.0, 0.1, "suffix:m") var pipe_distance: float = 23.6
## Water from the hose, whatever the weather. A garden tap left on gives about this.
@export_range(0.0, 2.0, 0.01, "suffix:L/s") var hose_flow: float = 0.3
## How fast the water leaves the end of the hose.
@export_range(0.1, 6.0, 0.05, "suffix:m/s") var hose_speed: float = 1.5
## Water from the pipe through the curb at the height of the storm: a whole roof's worth.
@export_range(0.0, 10.0, 0.05, "suffix:L/s") var pipe_flow: float = 2.0
## How fast it shoots out of the pipe, with the fall from the roof behind it.
@export_range(0.1, 6.0, 0.05, "suffix:m/s") var pipe_speed: float = 2.2
## The curb pipe runs at its full flow whatever the weather: a pool being
## drained, not roof water.
@export var pipe_steady: bool = false
## Water that falls into the gutter spreads outward from where it lands at
## this share of the speed it hit at. The rest is lost in the splash.
@export_range(0.0, 1.0, 0.01) var fall_spread: float = 0.5
## How much of the push of falling water a hull under it takes. 1 is all
## of what lands on it, 0 is none.
@export_range(0.0, 1.0, 0.01) var fall_force: float = 0.5
## How much of the water that lands on a hull comes aboard: it fills bottle caps and soaks paper.
@export_range(0.0, 1.0, 0.01) var fall_drench: float = 0.6

@export_group("Grate")
## Distance along the gutter of the broken drain grate.
@export_range(0.0, 200.0, 0.1, "suffix:m") var grate_distance: float = 33.5
## How far out from the curb it lies.
@export_range(0.0, 2.0, 0.01, "suffix:m") var grate_offset: float = 0.3
## Half its width.
@export_range(0.03, 0.5, 0.005, "suffix:m") var grate_radius: float = 0.14
## How much of the water over the middle of it goes down each second.
@export_range(0.0, 60.0, 0.5, "suffix:/s") var grate_drain: float = 10.0

@export_group("Cars")
## How fast a car drives down the street.
@export_range(1.0, 20.0, 0.5, "suffix:m/s") var car_speed: float = 7.0
## How long after the start the first car comes.
@export_range(0.0, 120.0, 1.0, "suffix:s") var car_first_wait: float = 12.0
## Shortest and longest wait between cars. Set the longest to 0 for an empty street.
@export_range(0.0, 120.0, 1.0, "suffix:s") var car_gap_min: float = 14.0
@export_range(0.0, 240.0, 1.0, "suffix:s") var car_gap_max: float = 32.0
## How close to the curb, and how far from it, a car's near wheels may run.
@export_range(0.5, 3.0, 0.05, "suffix:m") var car_wheel_near: float = 0.95
@export_range(0.5, 3.0, 0.05, "suffix:m") var car_wheel_far: float = 1.4
## How far toward the curb a wheel flings water.
@export_range(0.1, 2.0, 0.05, "suffix:m") var car_splash_throw: float = 0.8
## How fast that water is moving toward the curb when it lands.
@export_range(0.0, 8.0, 0.1, "suffix:m/s") var car_splash_speed: float = 3.8
## Peak depth flux entrained by the tyre spray, limited by water at the wheel.
@export_range(0.0, 1.0, 0.01, "suffix:m/s") var car_splash_water: float = 0.32
## Share of that it still flings in a drizzle, when the road is barely wet.
@export_range(0.0, 1.0, 0.05) var car_splash_dry: float = 0.3
## How much of the car's own speed the flung water keeps along the street.
@export_range(0.0, 1.0, 0.05) var car_drag_along: float = 0.25
## How hard a tyre shoves standing water it runs through.
@export_range(0.0, 100.0, 1.0, "suffix:/s") var car_shove: float = 30.0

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

@export_group("Street cred")
## Street cred for each metre of gutter a boat got down, when it reaches the drain.
@export_range(0.0, 5.0, 0.05) var cred_per_metre: float = 0.5
## How much of that is for bringing the whole boat home: a boat that
## arrives as one twig earns the rest.
@export_range(0.0, 1.0, 0.05) var cred_whole_share: float = 0.5
## Each gutter after the first is worth this much more.
@export_range(0.0, 2.0, 0.05) var cred_gutter_step: float = 0.25
## A bonus the first time a gutter's drain is reached, and what each lift back into the water costs.
@export_range(0, 200, 1) var cred_first_clear: int = 20
@export_range(0, 50, 1) var cred_nudge_cost: int = 2
## The ranks, lowest first, and the street cred each takes.
@export var cred_ranks: Array[String] = [
	"Puddle jumper", "Deck hand", "Bosun", "Skipper", "Captain", "Commodore", "Admiral of the gutter",
]
@export var cred_rank_at: PackedInt32Array = PackedInt32Array([0, 30, 70, 120, 190, 280, 400])
## A second thing some ranks let the kid raid the kitchen drawer for. Empty for nothing.
@export var cred_rank_extras: Array[StringName] = [&"", &"candle", &"balloon", &"", &"tea_light", &"", &""]
## What each rank lets the kid raid the kitchen for, by its name in the parts. Empty for nothing.
@export var cred_rank_gifts: Array[StringName] = [&"", &"tissue", &"ice_cube", &"sugar_cube", &"sponge", &"soap", &"foil_dish"]
## How likely a kid from the street is to hand over a part after a boat reaches the drain.
@export_range(0.0, 1.0, 0.05) var gift_chance: float = 0.6
## How many boats the hall of fame has room for.
@export_range(1, 30, 1) var hall_room: int = 12
## Scrapping a kept boat gives one more part for every so many storm drains it reached, up to a most.
@export_range(1, 10, 1) var scrap_drains_per_part: int = 2
@export_range(0, 10, 1) var scrap_bonus_most: int = 3

@export_group("Make a gutter")
## How long a short, a medium and a long gutter are.
@export var maker_lengths: PackedFloat32Array = PackedFloat32Array([20.0, 36.0, 56.0])
## How far a nearly flat, a sloping and a steep gutter fall for each metre.
@export var maker_slopes: PackedFloat32Array = PackedFloat32Array([0.006, 0.018, 0.04])
## How far round a gutter with one bend turns.
@export_range(0.0, 60.0, 1.0, "radians_as_degrees") var maker_bend: float = 0.42
## How far a wiggly gutter swings to each side of straight on, and how much gutter each wiggle takes.
@export_range(0.0, 40.0, 1.0, "radians_as_degrees") var maker_wiggle: float = 0.23
@export_range(8.0, 60.0, 1.0, "suffix:m") var maker_wiggle_every: float = 20.0
## The path is drawn with a point about this often.
@export_range(2.0, 20.0, 0.5, "suffix:m") var maker_piece: float = 6.0
## Things go no nearer the top of the gutter than this, and no nearer the bottom than that.
@export_range(1.0, 10.0, 0.5, "suffix:m") var maker_first: float = 3.5
@export_range(2.0, 15.0, 0.5, "suffix:m") var maker_end_room: float = 5.5
## How much gutter each thing needs to itself.
@export_range(0.5, 10.0, 0.5, "suffix:m") var maker_spacing: float = 2.5
## How hard light, heavy and wild rain come down, against the club's own storm.
@export var maker_rain: PackedFloat32Array = PackedFloat32Array([0.6, 1.0, 1.4])
## How long the storm lasts over a made gutter: this, and this much more for each metre of it.
@export_range(30.0, 300.0, 5.0, "suffix:s") var maker_storm_base: float = 70.0
@export_range(0.0, 10.0, 0.1, "suffix:s") var maker_storm_per_metre: float = 3.0

@export_group("Damage you can see")
## How far a part that has worked loose hangs askew.
@export_range(0.0, 45.0, 0.5, "radians_as_degrees") var loose_lean: float = 0.21
## The splash where a part tears off: how wide, and how much water it throws up.
@export_range(0.01, 0.5, 0.01, "suffix:m") var break_splash_reach: float = 0.06
@export_range(0.0, 0.05, 0.001, "suffix:m") var break_splash_depth: float = 0.006
## How fast a torn-off part is thrown clear of the boat.
@export_range(0.0, 2.0, 0.01, "suffix:m/s") var break_kick: float = 0.12
## How long a sinking boat is watched going under before the report comes up.
@export_range(0.0, 10.0, 0.1, "suffix:s") var sink_watch: float = 2.4

@export_group("Things that happen")
## Seconds after a boat goes in before anything can happen.
@export_range(0.0, 120.0, 1.0, "suffix:s") var happening_first_wait: float = 9.0
## The shortest and longest wait between one thing happening and the
## next, in middling rain. Set the longest to 0 for a street where nothing happens.
@export_range(0.0, 240.0, 1.0, "suffix:s") var happening_gap_min: float = 10.0
@export_range(0.0, 240.0, 1.0, "suffix:s") var happening_gap_max: float = 24.0
## How likely each thing is, against the others: car, wave, cloudburst,
## flurry, ball, duck, hydrant. 0 takes one off a street.
@export var happening_chances: Dictionary[StringName, float] = {
	&"car": 3.0, &"wave": 2.5, &"cloudburst": 2.0, &"flurry": 2.0, &"ball": 1.5, &"duck": 1.0, &"hydrant": 1.0,
	&"rival": 1.5, &"leaves": 2.0, &"thunder": 1.2, &"bottle": 1.5, &"hail": 1.0, &"flip_flop": 1.0, &"sun": 1.2,
}
## A wave: someone upstream empties a bucket. How much water.
@export_range(0.0, 60.0, 0.5, "suffix:L") var wave_water: float = 14.0
## How long the bucket takes to empty.
@export_range(0.2, 10.0, 0.1, "suffix:s") var wave_time: float = 1.6
## How far upstream of the boat it lands.
@export_range(0.5, 20.0, 0.1, "suffix:m") var wave_behind: float = 2.6
## How far along the gutter the water lands. It lands a little over half as far across.
@export_range(0.1, 2.0, 0.05, "suffix:m") var wave_reach: float = 0.4
## How fast the water is going downstream when it lands, and how hard it drags the water there with it.
@export_range(0.0, 5.0, 0.1, "suffix:m/s") var wave_speed: float = 1.6
@export_range(0.0, 60.0, 0.5, "suffix:/s") var wave_shove: float = 6.0
## A cloudburst: how much harder the rain comes down, and for how long.
@export_range(0.0, 1.0, 0.01) var cloudburst_gain: float = 0.35
@export_range(1.0, 60.0, 0.5, "suffix:s") var cloudburst_time: float = 9.0
## A flurry: how hard the gust is against what the storm can manage, how
## many twigs it throws in, and how far ahead of the boat at most.
@export_range(0.5, 3.0, 0.05) var flurry_gust: float = 1.4
@export_range(0, 12, 1) var flurry_twigs: int = 4
@export_range(1.0, 20.0, 0.5, "suffix:m") var flurry_ahead: float = 5.0
## A ball: how far ahead of the boat it rolls in, how far out on the road
## it starts, and how fast it is rolling.
@export_range(0.5, 20.0, 0.5, "suffix:m") var ball_ahead: float = 3.0
@export_range(0.2, 3.0, 0.05, "suffix:m") var ball_from: float = 1.0
@export_range(0.0, 5.0, 0.1, "suffix:m/s") var ball_speed: float = 1.2
## Somebody else's paper boat: how far behind your boat it is let go.
@export_range(0.0, 5.0, 0.1, "suffix:m") var rival_behind: float = 0.7
## Leaves coming down off a tree: how many, and over how long a stretch ahead of the boat.
@export_range(0, 20, 1) var leaf_fall_count: int = 7
@export_range(0.5, 10.0, 0.1, "suffix:m") var leaf_fall_reach: float = 3.0
## Thunder: how long after the flash the gust arrives, how hard it blows
## against what the storm can manage, and how much harder it rains after, for how long.
@export_range(0.5, 3.0, 0.05) var thunder_gust: float = 1.8
@export_range(0.0, 1.0, 0.01) var thunder_gain: float = 0.25
@export_range(1.0, 60.0, 0.5, "suffix:s") var thunder_time: float = 7.0
## What very near thunder does to the gutter: how many rings it shakes up on
## the water, how high each is, and how fast it knocks the boat upward.
@export_range(0, 60) var thunder_ripples: int = 24
@export_range(0.0, 0.02, 0.0005, "suffix:m") var thunder_ripple: float = 0.004
@export_range(0.0, 1.0, 0.01, "suffix:m/s") var thunder_knock: float = 0.12
## How far very near thunder shakes the camera.
@export_range(0.0, 0.05, 0.001, "suffix:m") var thunder_shake: float = 0.008
## Hail: how long it lasts, how many stones a second land near the boat,
## how far from it at most, how hard one knocks the boat (as newton
## seconds) and how much water one throws up.
@export_range(0.5, 30.0, 0.5, "suffix:s") var hail_time: float = 5.0
@export_range(0.0, 120.0, 1.0, "suffix:/s") var hail_rate: float = 30.0
@export_range(0.05, 3.0, 0.05, "suffix:m") var hail_reach: float = 0.45
@export_range(0.0, 0.02, 0.0001, "suffix:N s") var hail_knock: float = 0.0005
@export_range(0.0, 0.02, 0.0005, "suffix:m") var hail_splash: float = 0.003
## A bottle: how far behind the boat it drops in, and how much faster than the water it is going.
@export_range(0.5, 10.0, 0.1, "suffix:m") var bottle_behind: float = 2.2
@export_range(0.0, 3.0, 0.05, "suffix:m/s") var bottle_speed: float = 0.5
## A break in the clouds: how much the rain eases, and for how long.
@export_range(0.0, 1.0, 0.01) var sun_ease: float = 0.4
@export_range(1.0, 60.0, 0.5, "suffix:s") var sun_time: float = 12.0

@export_group("Finds")
## How many boat parts are caught in a gutter at the start of a run.
@export_range(0, 8, 1) var finds_per_run: int = 2
## How close the boat has to pass to pick one up.
@export_range(0.02, 1.0, 0.01, "suffix:m") var find_reach: float = 0.14
## How far past the launch the first one can be.
@export_range(0.0, 20.0, 0.5, "suffix:m") var find_first: float = 4.0
## How far out from the middle of the channel one can be caught.
@export_range(0.02, 1.0, 0.01, "suffix:m") var find_spread: float = 0.22
## How much more often a kind the kid has never had turns up.
@export_range(1.0, 10.0, 0.5) var find_new_bias: float = 3.0
## How high over a find its tag hangs, and from how far off it shows.
@export_range(0.0, 0.5, 0.01, "suffix:m") var find_tag_height: float = 0.07
@export_range(0.5, 20.0, 0.5, "suffix:m") var find_tag_range: float = 4.0
## Nearest a piece slides in ahead of the boat.
@export_range(1.0, 30.0, 0.5, "suffix:m") var debris_ahead_min: float = 5.0
## Farthest a piece slides in ahead of the boat.
@export_range(1.0, 30.0, 0.5, "suffix:m") var debris_ahead_max: float = 9.0

@export_group("Storm drain")
## How this gutter ends. "curb" is an opening in the curb. "grate" is a hole
## in the bottom of the gutter whose grate has lost its middle bars. "pipe"
## is a round pipe that a stream runs away into under a lane.
@export_enum("curb", "grate", "pipe") var ending: String = "curb"
## Radius of that pipe.
@export_range(0.15, 1.0, 0.01, "suffix:m") var end_pipe_radius: float = 0.42
## Length of the drain opening in the curb.
@export_range(0.3, 5.0, 0.05, "suffix:m") var drain_length: float = 1.6
## Height of the drain opening.
@export_range(0.03, 0.14, 0.005, "suffix:m") var drain_height: float = 0.11
## How far below the gutter the throat of the drain is.
@export_range(0.0, 0.3, 0.005, "suffix:m") var drain_throat_drop: float = 0.05
## How much of the water inside the opening goes down the drain each second.
@export_range(0.0, 60.0, 0.5, "suffix:/s") var drain_rate: float = 20.0
## Distance from the far end of the opening to the end of the block.
@export_range(0.2, 5.0, 0.05, "suffix:m") var drain_end_margin: float = 0.7
## How far the street rises past the drain to close off the gutter.
@export_range(0.05, 1.0, 0.01, "suffix:m") var drain_end_rise: float = 0.22
## A boat this close to the curb beside the opening is swallowed.
@export_range(0.1, 2.0, 0.01, "suffix:m") var drain_catch_width: float = 0.5
## How long a boat takes to slip down the drain.
@export_range(0.1, 3.0, 0.05, "suffix:s") var drain_swallow_time: float = 0.6
## Inside the drain: how long the boat takes to drop into the catch basin, and to be carried along it to the pipe.
@export_range(0.1, 3.0, 0.05, "suffix:s") var drain_fall_time: float = 0.45
@export_range(0.1, 6.0, 0.05, "suffix:s") var drain_drift_time: float = 2.0

@export_group("Kid")
## How tall the mouse pointer is, as a share of the screen's height. Big, so it is hard to lose.
@export_range(0.02, 0.12, 0.005) var cursor_size: float = 0.055
## How far from the camera the kid can reach to blow.
@export_range(0.5, 10.0, 0.1, "suffix:m") var kid_reach: float = 1.6
## Longer reach for tossing or retrieving stones down the block.
@export_range(2.0, 30.0, 0.5, "suffix:m") var rock_reach: float = 12.0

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
## Weight of a cubic metre of air.
@export_range(0.5, 2.0, 0.01, "suffix:kg/m³") var air_density: float = 1.2
## How hard moving air drags on what stands above the water: the drag coefficient on the side it shows.
@export_range(0.0, 3.0, 0.05) var air_drag: float = 1.2
## How far above its middle the air pushes a hull, in float depths. Higher heels it over more.
@export_range(0.0, 2.0, 0.05) var wind_heel: float = 0.4

@export_group("Rocks")
## How many rocks the kid has to set down.
@export_range(0, 20, 1) var rock_count: int = 12
## Half the width of a rock.
@export_range(0.02, 0.2, 0.005, "suffix:m") var rock_radius: float = 0.05
## Rocks can be set down this far out from the curb.
@export_range(0.2, 2.0, 0.05, "suffix:m") var rock_place_width: float = 1.5

@export_group("Sogginess")
## How much heavier a hull is when soaked through, as a share of its dry weight.
@export_range(0.0, 5.0, 0.05) var soggy_weight_gain: float = 1.5
## How many times faster a hull soaks when the waves are as tall as its sides.
@export_range(0.0, 50.0, 0.5) var splash_soak_boost: float = 4.5
## How many times faster a hull soaks when water is pouring over every side.
@export_range(0.0, 50.0, 0.5) var swamp_soak_boost: float = 12.0
## How fast paper tied to something wet soaks, against paper sitting in the water.
@export_range(0.0, 1.0, 0.01) var wick_from_touch: float = 0.35
## How fast the rain alone soaks paper, against paper sitting in the water.
@export_range(0.0, 1.0, 0.01) var rain_soak: float = 0.1
## How much faster ice melts and sugar dissolves in water tearing past at a metre a second.
@export_range(0.0, 10.0, 0.1) var melt_stir: float = 1.5
## How long a hull must be too soggy to float before it counts as sunk.
@export_range(0.0, 10.0, 0.1, "suffix:s") var sink_delay: float = 1.5

@export_group("Sails and parasols")
## How hard a mast has to be twisted at its foot to lean one radian, for
## a part of strength 1. Everything that stands on the boat (a sail, a
## parasol, a feather, a balloon on its tie) is a rod on a springy foot.
## The wind pushes at its middle, it leans until the foot pushes back as
## hard, and it sways there at a speed set by its own weight and height.
@export_range(0.0005, 0.05, 0.0001, "suffix:N·m") var rig_stiffness: float = 0.0036
## How much of that stiffness is left once the part's lashing has worked loose.
@export_range(0.05, 1.0, 0.05) var rig_loose_give: float = 0.6
## The furthest a part can lean before it is simply lying on the wind.
@export_range(5.0, 85.0, 1.0, "radians_as_degrees") var rig_lean_most: float = 0.96
## How quickly the swaying dies away: 0 never, 1 with no sway at all.
@export_range(0.02, 1.0, 0.01) var rig_sway_damping: float = 0.25
## How much of a knock to the boat goes into whipping its masts.
@export_range(0.0, 1.0, 0.05) var rig_knock_whip: float = 0.4
## The wind force that pulls a sail out of its lashings, mast and all, for
## a part that can take a knock of 1. A stronger part, or one held on with
## something stronger, takes more in proportion. One that has worked
## loose takes less.
@export_range(0.01, 1.0, 0.005, "suffix:N") var rig_tear_force: float = 0.05
## How long the wind must pull that hard before the sail goes.
@export_range(0.02, 2.0, 0.01, "suffix:s") var rig_tear_time: float = 0.25
## How squarely the wind must meet a sail for it to fill: 1 is face on.
## Below this it starts to flap, and edge on it only flaps.
@export_range(0.05, 0.9, 0.01) var sail_luff_from: float = 0.3
## How much a flapping sail drags, as a share of what it would catch face on.
@export_range(0.0, 0.6, 0.01) var sail_luff_drag: float = 0.12
## The wind pressure that fills a paper sail's belly all the way.
@export_range(0.2, 30.0, 0.1, "suffix:Pa") var sail_belly_pressure: float = 3.0
## How much of its belly a paper sail loses when it is soaked through. It hangs.
@export_range(0.0, 1.0, 0.05) var sail_soak_limp: float = 0.7
## How many times a second a flapping sail flaps.
@export_range(1.0, 20.0, 0.5, "suffix:Hz") var sail_flap_rate: float = 7.0
## The wind, in metres a second, that tears a dry paper sail or parasol to rags.
@export_range(1.0, 20.0, 0.1, "suffix:m/s") var paper_tear_wind: float = 6.0
## The wind that tears one that is soaked through.
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var paper_tear_wind_soaked: float = 3.0
## How soaked paper has to be before it starts to tear more easily.
@export_range(0.0, 0.95, 0.05) var paper_tear_soak: float = 0.5
## How long the wind must blow that hard before the paper goes.
@export_range(0.02, 2.0, 0.01, "suffix:s") var paper_tear_time: float = 0.3
## How much wind a torn sail still catches, as a share of what it caught whole.
@export_range(0.0, 1.0, 0.01) var tatter_share: float = 0.15
## How much wind a parasol catches standing straight up, as a share of
## what it catches when the wind gets right under it.
@export_range(0.05, 1.0, 0.01) var parasol_side_share: float = 0.3
## The wind that blows a parasol inside out. The kid's breath counts.
@export_range(0.5, 15.0, 0.1, "suffix:m/s") var parasol_flip_wind: float = 2.8
## How long it must blow that hard.
@export_range(0.02, 2.0, 0.01, "suffix:s") var parasol_flip_time: float = 0.2
## How much wind a parasol catches once it is inside out, as a share of what it caught side on.
@export_range(0.05, 1.5, 0.05) var parasol_inside_out_catch: float = 0.45
## How fast a parasol turns on its stick: turns a second for each metre a second of wind.
@export_range(0.0, 3.0, 0.05) var parasol_spin: float = 0.4
## How much a parasol shivers: radians for each metre a second of wind.
@export_range(0.0, 0.1, 0.002) var parasol_shiver: float = 0.02
## How much a feather trembles: radians for each metre a second of wind.
@export_range(0.0, 0.2, 0.005) var feather_tremble: float = 0.03
## How far the wind lifts the edge of a dry sheet of paper lying on the deck: radians for each metre a second.
@export_range(0.0, 0.5, 0.01) var sheet_flutter: float = 0.08
## How much of the box round a standing passenger the wind really has to push on.
@export_range(0.05, 1.0, 0.05) var figure_wind_share: float = 0.5
## A passenger whose lashing has worked loose is pushed over when the
## wind's push on it is this many times what would topple it standing free.
@export_range(0.2, 10.0, 0.1) var figure_loose_hold: float = 1.0
## How long the wind must push that hard.
@export_range(0.02, 2.0, 0.01, "suffix:s") var figure_tip_time: float = 0.2
## How far over a passenger that has fallen lies.
@export_range(30.0, 90.0, 1.0, "radians_as_degrees") var figure_fall: float = 1.4
## The wind that lays a candle flame half over.
@export_range(0.2, 10.0, 0.1, "suffix:m/s") var flame_lean_wind: float = 2.0
## How fast a torn scrap of paper falls through the air.
@export_range(0.05, 3.0, 0.05, "suffix:m/s") var scrap_fall: float = 0.45
## How long a torn scrap lies about after it comes down.
@export_range(1.0, 60.0, 1.0, "suffix:s") var scrap_life: float = 14.0

@export_group("Candle light")
## How bright a candle flame is drawn. At 1 its heart is white hot.
@export_range(0.0, 3.0, 0.05) var flame_brightness: float = 1.0
## How bright the light a flame throws is, after dark or under the culvert.
@export_range(0.0, 4.0, 0.01) var flame_light: float = 1.0
## How much of that light shows by day, as a share of what shows in the dark.
@export_range(0.0, 1.0, 0.01) var flame_light_by_day: float = 0.1
## How far a flame's light reaches.
@export_range(0.05, 2.0, 0.01, "suffix:m") var flame_light_reach: float = 0.25
## How far above the flame its light hangs. Nearer, and the wax under it burns out white.
@export_range(0.0, 0.1, 0.001, "suffix:m") var flame_light_lift: float = 0.03
## How fast the light fades with distance. 2 is how real light fades. Lower is gentler, and
## kinder to things a finger's width from the flame: the wax, and the roof of the culvert.
## Raise this and lower the brightness to match, or the other way about.
@export_range(0.1, 3.0, 0.05) var flame_light_falloff: float = 0.4
## How brightly a glow stick shines by itself.
@export_range(0.0, 4.0, 0.05) var glow_stick_shine: float = 0.45
## How bright the light a glow stick throws is in the dark. It dims by day as a flame's does.
@export_range(0.0, 2.0, 0.005) var glow_stick_light: float = 0.35
## How far a glow stick's light reaches.
@export_range(0.05, 2.0, 0.01, "suffix:m") var glow_stick_reach: float = 0.2


@export_group("Cups and floats")
## A cup set mouth down keeps its air until the boat leans this far: 1 is
## upright, 0 on its side. Glued shut against something, it never spills.
@export_range(0.0, 1.0, 0.01) var air_spill_lean: float = 0.55


@export_group("Candles and passengers")
## How likely a candle is to go out in a second of the hardest rain, out in the open.
@export_range(0.0, 2.0, 0.01, "suffix:/s") var flame_rain: float = 0.12
## How much of the rain still reaches a candle with a sail or a parasol standing by it.
@export_range(0.0, 1.0, 0.01) var flame_shelter: float = 0.15
## How close a sail has to stand to keep the rain off.
@export_range(0.005, 0.1, 0.001, "suffix:m") var flame_shelter_reach: float = 0.03
## How likely spray is to put it out in a second, with the boat fully splashed.
@export_range(0.0, 5.0, 0.05, "suffix:/s") var flame_splash: float = 0.5
## How long after the boat is set down before anything can put its candles out.
@export_range(0.0, 10.0, 0.1, "suffix:s") var flame_grace: float = 2.0
## Wind faster than this at the flame starts to blow it out.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var flame_wind_from: float = 2.2
## How much likelier it is to go out each second, for every metre a second over that.
@export_range(0.0, 2.0, 0.01) var flame_wind: float = 0.25
## How much of the candle has to be under water to drown the flame.
@export_range(0.1, 1.0, 0.01) var flame_dunk: float = 0.92
## How far the boat can lean before the flame goes: 1 is upright, 0 on its side.
@export_range(0.0, 1.0, 0.01) var flame_tip_over: float = 0.3
## How much of a passenger's fare is paid for each one that reaches the drain. 1 pays it in full.
@export_range(0.0, 3.0, 0.05) var fare_share: float = 1.0
## The most all the fares together can come to, as a share of what the
## voyage itself earned (before the bonus for a first clear). 1 means the
## passengers can at best double a voyage. 0 for no limit.
@export_range(0.0, 5.0, 0.05) var fare_cap: float = 1.0
## A balloon set out to one side turns the boat as well as pushing it.
## This is how much of its distance from the middle counts: 0 never
## turns the boat, 1 is the full twist of a push from out there.
@export_range(0.0, 1.0, 0.01) var jet_lever: float = 0.1
## A balloon pushes at full strength until this share of its air is left,
## then fades away to nothing.
@export_range(0.05, 1.0, 0.01) var jet_fade: float = 0.3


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
## How well the paper boat's folds lock one another: see OrigamiFold.locks.
@export_range(0.0, 1.0, 0.01) var paper_boat_locks: float = 0.6

@export_group("Origami")
## The pages of the origami book, by name. The steps of each fold are in
## origami/origami_steps.gd under the same name.
@export var folds: Dictionary[StringName, OrigamiFold] = {}
## How far down a gutter the torn page of an origami fold is caught, as a
## share of the way from the first find to the drain.
@export_range(0.0, 1.0, 0.01) var page_caught_at: float = 0.6
## How much of its soaking rate paper keeps where it is above the water,
## with only the rain and the spray to wet it. Paper under water soaks at
## twice the rate less this.
@export_range(0.0, 1.0, 0.01) var paper_dry_soak: float = 0.8
## How fast the wet spreads through a sheet from its wetter parts to its
## drier ones: the share of the difference made up each second.
@export_range(0.0, 0.5, 0.001) var paper_wick_rate: float = 0.03
## The most speed anything folded from paper can have, however hard it is
## hit: about what a gale could give it.
@export_range(1.0, 30.0, 0.5, "suffix:m/s") var paper_top_speed: float = 8.0
## How far over a folded hull has to lean before water comes in over its
## side all along it, and it soaks as fast as a swamped one.
@export_range(20.0, 120.0, 1.0, "suffix:°") var paper_ships_lean: float = 65.0
## How wet a part of the hull has to be before a fold that nothing locks lets go.
@export_range(0.0, 1.0, 0.01) var fold_opens_loose: float = 0.2
## How wet it has to be before a fold whose layers are tucked into each other lets go.
@export_range(0.0, 1.0, 0.01) var fold_opens_locked: float = 0.55
## How much wetter than that it has to get before the fold is fully undone.
@export_range(0.02, 1.0, 0.01) var fold_open_span: float = 0.3
## How much of its height a wall loses when its folds are fully undone.
@export_range(0.0, 1.0, 0.01) var fold_flatten: float = 0.85
## How far outward a wall lies down, as a share of the height it lost.
@export_range(0.0, 1.5, 0.01) var fold_splay: float = 0.7
## How much a soaked wall sags before any fold lets go, as a share of its height.
@export_range(0.0, 1.0, 0.01) var paper_slump: float = 0.3
## How much of the water a soaked part of the hull lets through. At 1 soaked paper keeps nothing out.
@export_range(0.0, 1.0, 0.01) var paper_leak: float = 0.8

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

@export_group("Gutters")
## The gutters to work through, in order.
@export var gutters: Array[Gutter] = []

@export_group("Wind")
## How long after the storm starts before the first gust.
@export_range(0.0, 120.0, 1.0, "suffix:s") var wind_first_wait: float = 18.0
## Time between gusts in a drizzle and in a downpour.
@export_range(1.0, 120.0, 1.0, "suffix:s") var wind_gap_drizzle: float = 30.0
@export_range(1.0, 120.0, 1.0, "suffix:s") var wind_gap_downpour: float = 9.0
## How long a gust takes to pass over.
@export_range(0.5, 20.0, 0.1, "suffix:s") var wind_gust_min: float = 2.5
@export_range(0.5, 20.0, 0.1, "suffix:s") var wind_gust_max: float = 5.0
## How fast the air moves at the peak of a gust, at head height (2 m up),
## which is what you would feel on your face. Down where the boats are it
## is about half that, and less again behind the curb.
@export_range(0.0, 25.0, 0.1, "suffix:m/s") var wind_speed_drizzle: float = 2.0
@export_range(0.0, 25.0, 0.1, "suffix:m/s") var wind_speed_downpour: float = 7.0
## The wind that blows all the time, between gusts, as a share of a gust's peak.
@export_range(0.0, 1.0, 0.01) var wind_steady: float = 0.2
## How unsteady the wind is from moment to moment and place to place, as a
## share of its own speed. Near the ground in a street it is about 0.2.
@export_range(0.0, 0.6, 0.01) var wind_gustiness: float = 0.2
## How long the wind runs ahead of the rain, and how much harder it has to be about to rain for a squall's front to blow in.
@export_range(0.0, 20.0, 0.5, "suffix:s") var wind_lead: float = 5.0
@export_range(0.02, 1.0, 0.01) var wind_front_rise: float = 0.14
## Leaves start to blow about once the wind at head height passes this.
@export_range(0.0, 5.0, 0.05, "suffix:m/s") var wind_leaves_from: float = 0.5
## How long a blowing leaf is.
@export_range(0.01, 0.2, 0.005, "suffix:m") var wind_leaf_size: float = 0.06
## How big the flurries in the wind are.
@export_range(0.3, 20.0, 0.1, "suffix:m") var wind_flurry_size: float = 2.5
## How rough the ground is to the wind (its roughness length). It sets how
## fast the wind dies away toward the ground: wind at height z is the wind
## at head height times ln(z / this) / ln(2 m / this).
@export_range(0.0002, 0.05, 0.0002, "suffix:m") var wind_roughness: float = 0.002
## How far out from the curb its shelter reaches when the wind blows off
## the sidewalk, in curb heights.
@export_range(0.0, 20.0, 0.5) var wind_lee_reach: float = 7.0
## How much of the wind across the street is left in the shelter of the curb.
@export_range(0.0, 1.0, 0.01) var wind_lee_left: float = 0.25
## How hard the air pushes on a leaf sail held square to it. About 1.2 for a small flat plate.
@export_range(0.0, 3.0, 0.05) var sail_force: float = 1.2

@export_group("Flutter")
## Everything here is about light things moving in the wind: a leaf on
## the water, a crisp packet, a feather, the leaves along the road, the
## trees. All of them take the wind from the same place the boats do.
##
## A leaf, a crisp packet or a feather is a thin plate. Air meeting it at
## an angle pushes square to it, harder the bigger the angle, up to this
## much of the full push of the wind on its area.
@export_range(0.2, 3.0, 0.05) var plate_push_most: float = 1.2
## How fast that push builds as the plate tilts into the wind. A thin flat
## plate gains about 6.3 for a tilt of one radian.
@export_range(0.5, 8.0, 0.1) var plate_push_slope: float = 6.3
## The push lands ahead of the plate's middle, toward the edge the wind
## meets first, by this share of its length. That is what lifts the
## windward edge, and what turns a leaf over. About a quarter for a flat plate.
@export_range(0.0, 0.5, 0.01) var plate_push_ahead: float = 0.25
## How much a dry leaf curls up at its edges, as a tilt in radians. The
## curl is what lets wind get under a leaf that is lying flat.
@export_range(0.0, 0.6, 0.01, "suffix:rad") var leaf_curl: float = 0.22
## How much of that curl is left when the leaf is soaked through and limp.
@export_range(0.0, 1.0, 0.01) var leaf_curl_soaked: float = 0.15
## How fast a downpour soaks a leaf or a feather lying out in it, as a
## share a second. In a drizzle it is that much slower. Foil does not soak.
@export_range(0.0, 0.5, 0.005) var leaf_rain_soak: float = 0.03
## The air breaks away from an edge in beats: so many for each length of
## the plate that the wind blows past it (about 0.2 for a flat plate). At
## 2 m/s a 10 cm leaf trembles four times a second.
@export_range(0.02, 1.0, 0.01) var flutter_beat: float = 0.2
## How much the push swells and slackens with each beat, as a share of itself.
@export_range(0.0, 1.5, 0.05) var flutter_depth: float = 0.6
## How hard each beat rocks the plate from side to side, as a share of the
## wind's push on it times its width.
@export_range(0.0, 1.0, 0.01) var flutter_rock: float = 0.2
## How hard each beat twists it round, the same way.
@export_range(0.0, 0.5, 0.005) var flutter_twist: float = 0.03
## Water holds on to a thing lying on it, by its skin: so many newtons for
## each metre of edge the wind has to peel up. For clean water it is 0.07,
## for the dirty water in a gutter rather less. With this a dry leaf on
## the water turns over when the air at it passes about 2.5 m/s: a breath
## from a hand's width away, or the peak of a gust in a downpour.
@export_range(0.0, 0.3, 0.005, "suffix:N/m") var water_skin_hold: float = 0.045
## Trembling you can see even when the water holds the leaf flat: the
## edge that is clear of the water bends up and shakes. How far it lifts
## for each pascal of wind pressure on it, in radians, when dry.
@export_range(0.0, 0.5, 0.005, "suffix:rad/Pa") var leaf_edge_give: float = 0.09
## The most the edge bends.
@export_range(0.0, 1.5, 0.01, "suffix:rad") var leaf_edge_most: float = 0.6
## How high leaves let go by a tree start out above the water.
@export_range(0.1, 6.0, 0.1, "suffix:m") var leaf_fall_from_min: float = 0.5
@export_range(0.1, 6.0, 0.1, "suffix:m") var leaf_fall_from_max: float = 1.8

@export_subgroup("Leaves on the road")
## How many dead leaves lie about on the road and the sidewalk.
@export_range(0, 400, 1) var road_leaves: int = 70
## How far up and down the street from where the camera looks they are kept.
@export_range(1.0, 30.0, 0.5, "suffix:m") var road_leaf_range: float = 7.0
## Weight of one dry leaf, and how much heavier it is wet.
@export_range(0.0001, 0.005, 0.0001, "suffix:kg") var road_leaf_weight: float = 0.0006
@export_range(0.0, 4.0, 0.05) var road_leaf_wet_gain: float = 0.8
## Area of one, flat.
@export_range(0.0005, 0.02, 0.0001, "suffix:m²") var road_leaf_area: float = 0.003
## How much it grips the ground: dry on dry, and stuck down wet. With
## these a dry leaf goes when the wind at head height passes about
## 4.5 m/s, a half-wet one at 7 and a sodden one only in the peak of the
## worst gusts, near 10.
@export_range(0.0, 2.0, 0.01) var road_leaf_grip_dry: float = 0.35
@export_range(0.0, 6.0, 0.01) var road_leaf_grip_wet: float = 0.6
## How fast a leaf wets in a downpour, and how fast it dries when it has
## stopped. Shares a second. A leaf in the open wets right through, one
## under a tree or against a wall only a fifth of the way.
@export_range(0.0, 1.0, 0.005) var road_leaf_wetting: float = 0.05
@export_range(0.0, 1.0, 0.005) var road_leaf_drying: float = 0.02
## How much of the wind's speed a tumbling leaf loses to the ground each second.
@export_range(0.0, 20.0, 0.1) var road_leaf_scuff: float = 3.0
## The share of a skittering leaf's speed that goes into hops off the ground.
@export_range(0.0, 1.0, 0.01) var road_leaf_hop: float = 0.3
## How far above the ground a leaf's middle is when it lies flat, and the
## height its wind is taken at when it stands on edge.
@export_range(0.001, 0.05, 0.001, "suffix:m") var road_leaf_lie: float = 0.004
@export_range(0.005, 0.1, 0.001, "suffix:m") var road_leaf_stand: float = 0.03

@export_subgroup("Trees and grass")
## How far the top of a tree leans in a wind of 5 m/s at head height. It
## goes with the square of the wind: a 10 m/s gust leans it four times as far.
@export_range(0.0, 1.0, 0.005, "suffix:m") var sway_tree_lean: float = 0.08
## How many times a second it rocks.
@export_range(0.05, 5.0, 0.05, "suffix:Hz") var sway_tree_rate: float = 0.45
## How far each leaf shivers for each metre a second of wind.
@export_range(0.0, 0.05, 0.0005, "suffix:m") var sway_tree_shiver: float = 0.005
## The same for the hedge, the grass and the flowers.
@export_range(0.0, 0.3, 0.001, "suffix:m") var sway_hedge_lean: float = 0.02
@export_range(0.05, 8.0, 0.05, "suffix:Hz") var sway_hedge_rate: float = 1.3
@export_range(0.0, 0.05, 0.0005, "suffix:m") var sway_hedge_shiver: float = 0.003
@export_range(0.0, 0.2, 0.001, "suffix:m") var sway_grass_lean: float = 0.02
@export_range(0.05, 8.0, 0.05, "suffix:Hz") var sway_grass_rate: float = 2.4
@export_range(0.0, 0.02, 0.0001, "suffix:m") var sway_grass_shiver: float = 0.0008
@export_range(0.0, 0.2, 0.001, "suffix:m") var sway_flower_lean: float = 0.035
@export_range(0.05, 8.0, 0.05, "suffix:Hz") var sway_flower_rate: float = 1.7
@export_range(0.0, 0.02, 0.0001, "suffix:m") var sway_flower_shiver: float = 0.0006
## How many times a second leaves shiver in still air, and how much
## faster for each metre a second of wind.
@export_range(0.0, 10.0, 0.1, "suffix:Hz") var sway_shiver_rate: float = 1.5
@export_range(0.0, 5.0, 0.05) var sway_shiver_quicken: float = 0.9

@export_subgroup("Finds and the leaf dam")
## How far a find caught in the water tips with the slope of the water under it.
@export_range(0.0, 3.0, 0.05) var find_tip: float = 1.0
## How far it swings round for each metre a second of water going past.
@export_range(0.0, 3.0, 0.05, "suffix:rad") var find_swing: float = 0.5
## How many of the leaf dam's leaves lie on top, where the wind can get at them.
@export_range(0, 260, 1) var leaf_dam_loose: int = 70

@export_group("Fire hydrant")
@export_range(0.0, 200.0, 0.1, "suffix:m") var hydrant_distance: float = 25.0
## How far back from the curb it stands.
@export_range(0.2, 2.0, 0.01, "suffix:m") var hydrant_setback: float = 0.5
## How much water comes out of it.
@export_range(0.0, 30.0, 0.1, "suffix:L/s") var hydrant_flow: float = 9.0
## How fast the jet leaves the nozzle.
@export_range(0.5, 8.0, 0.1, "suffix:m/s") var hydrant_jet_speed: float = 2.0
## How hard the jet drags the water it lands in along with it.
@export_range(0.0, 60.0, 0.5, "suffix:/s") var hydrant_shove: float = 12.0
## How far through the storm it lets go by itself.
@export_range(0.0, 1.0, 0.01) var hydrant_burst_at: float = 0.3
## How long it runs once it has.
@export_range(1.0, 120.0, 1.0, "suffix:s") var hydrant_burst_length: float = 22.0

@export_group("Burst water main")
@export_range(0.0, 200.0, 0.1, "suffix:m") var main_distance: float = 30.5
## How far out in the road the break is.
@export_range(0.3, 1.7, 0.01, "suffix:m") var main_offset: float = 1.15
@export_range(0.05, 0.5, 0.01, "suffix:m") var main_radius: float = 0.2
## How much water wells out of it once it has let go, storm or no storm.
@export_range(0.0, 20.0, 0.1, "suffix:L/s") var main_flow: float = 6.0
## How fast the water leaves the break, upward and outward.
@export_range(0.1, 5.0, 0.05, "suffix:m/s") var main_speed: float = 1.4
## How far through the storm the main lets go. Before that the road is only cracked.
@export_range(0.0, 1.0, 0.01) var main_burst_at: float = 0.12
## When it lets go it gushes this many times harder at first.
@export_range(1.0, 6.0, 0.1) var main_gush: float = 3.0
## How long that first gush takes to die down.
@export_range(0.5, 20.0, 0.5, "suffix:s") var main_gush_time: float = 5.0
## How much the flow throbs once it has settled, as a share of itself.
@export_range(0.0, 0.9, 0.01) var main_throb: float = 0.35
## How far the road has heaved up round the break.
@export_range(0.0, 0.1, 0.001, "suffix:m") var main_heave: float = 0.025

@export_group("Nudging")
## How many times in a run the kid can lift a stranded boat back into the water.
@export_range(0, 10, 1) var nudge_count: int = 3
## What each lift adds to the run's time.
@export_range(0.0, 60.0, 0.5, "suffix:s") var nudge_time_cost: float = 5.0
## How much soggier wet hands leave a paper boat.
@export_range(0.0, 1.0, 0.01) var nudge_soggy: float = 0.1

@export_group("Ship building")
## What there is to tie and stick parts together with.
@export var binders: Dictionary[StringName, Binder] = {}
## Everything a boat can be built from. Each one is a BoatPart: add a new
## one here and it turns up on the build bench.
@export var parts: Dictionary[StringName, BoatPart] = {}
## Parts snap to a grid this fine on the bench.
@export_range(0.0005, 0.02, 0.0005, "suffix:m") var bench_snap: float = 0.0025
## How wide the bench is.
@export_range(0.1, 1.0, 0.01, "suffix:m") var bench_width: float = 0.36
## How long the bench is, bow to stern.
@export_range(0.1, 1.0, 0.01, "suffix:m") var bench_length: float = 0.26
## How far a click turns a part.
@export_range(5.0, 90.0, 5.0, "suffix:°") var bench_turn: float = 45.0
## How much better each extra lashing holds a part on, up to four.
@export_range(0.0, 1.0, 0.05) var lashing_share: float = 0.2
## A knock this share of what would take a part off is hard enough to
## work its knots looser. Softer knocks do nothing at all.
@export_range(0.1, 1.0, 0.05) var loosen_share: float = 0.8
## How much weaker a part's knots are when they have worked all the way loose.
@export_range(0.1, 1.0, 0.05) var loose_strength: float = 0.6
## How long after a knock works a part loose before another knock can take it off.
@export_range(0.0, 5.0, 0.1, "suffix:s") var loose_grace: float = 1.5

@export_subgroup("How lashings let go")
## A knock softer than this is a bump: the boat feels it, and nothing on
## it shifts. The ordinary bumps of a gentle gutter are softer than this.
@export_range(0.0, 3.0, 0.05, "suffix:m/s") var bump_knock: float = 0.6
## How far its knots must have worked loose (0 fresh, 1 undone) before a
## part hangs askew and counts as loose. A knock can take a loose part off.
@export_range(0.05, 0.95, 0.05) var loose_at: float = 0.3
## How loose a hard knock leaves a part whose knots were sound, and how
## loose the kid's fingers leave the one they fumble.
@export_range(0.1, 0.95, 0.05) var knocked_slack: float = 0.5
## How much looser a hard knock works a knot, for a knock exactly as hard
## as the part can take.
@export_range(0.0, 1.0, 0.05) var knock_slack: float = 0.3
## A knock this many times what a part can take knocks it clean off,
## sound knots or not. Anything less leaves sound knots loose instead.
@export_range(1.0, 5.0, 0.1) var clean_off_share: float = 2.5
## Water has to pull at a part with more than this share of what it can
## take before its knots start to work loose. Ordinary sailing stays
## well under it.
@export_range(0.0, 2.0, 0.05) var slack_from: float = 0.7
## How fast knots work loose while the water pulls harder than that: this
## much in a second for every time over what the part can take. At 1 the
## knots are undone and the part is off.
@export_range(0.0, 5.0, 0.05, "suffix:/s") var slack_rate: float = 0.3
## How wet a taped join is (0 dry, 1 soaked and peeling) when the tape
## is soggy: the game says so, and from here water can pull the part off.
@export_range(0.1, 0.95, 0.05) var tape_soggy: float = 0.6
## How long the heaviest rain takes to soak a taped join that stays out
## of the water. Long enough to finish a short gutter.
@export_range(10.0, 1200.0, 10.0, "suffix:s") var join_rain_time: float = 240.0
## How long the roughest spray takes to soak a taped join right at the waterline.
@export_range(1.0, 300.0, 1.0, "suffix:s") var join_splash_time: float = 40.0
## How high above the water spray reaches a taped join. Half way up, it
## wets it half as fast.
@export_range(0.002, 0.2, 0.001, "suffix:m") var join_spray_reach: float = 0.015
## How long a taped join lasts stuck to something soaked right through.
## Less wet, in proportion longer.
@export_range(5.0, 1200.0, 5.0, "suffix:s") var join_touch_time: float = 150.0
## How soaked paper has to be before it tears away from whatever is
## holding it: glue, tape or string.
@export_range(0.3, 1.0, 0.01) var paper_join_tear_soak: float = 0.95
## How much of a lashing's hold is left on paper that is soaked, just before it tears.
@export_range(0.0, 1.0, 0.01) var paper_wet_hold: float = 0.25
## How much of an ice cube, a sugar cube or a sliver of soap has to be
## gone before it slips out of whatever was holding it.
@export_range(0.1, 1.0, 0.01) var melt_lets_go: float = 0.65
@export_subgroup("")
## How much of the speed of water tearing past a part pulls at its
## lashings the way a knock would.
@export_range(0.0, 2.0, 0.05) var water_wrench: float = 0.75
## How long water has to keep tearing at a part before it counts.
@export_range(0.01, 0.5, 0.005, "suffix:s") var knock_window: float = 0.06
## A fresh boat cannot be damaged for this long, while it drops into the water.
@export_range(0.0, 3.0, 0.1, "suffix:s") var knock_grace: float = 0.8
## How long water must be over the rim of a bottle cap before it fills.
@export_range(0.0, 2.0, 0.05, "suffix:s") var swamp_time: float = 0.25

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
## An empty plastic bottle with its cap on. Rides high and rolls.
@export var plastic_bottle: BoatMaterial
## A big fallen leaf. Nearly weightless.
@export var big_leaf: BoatMaterial
## A foam flip flop. Flat, wide and unsinkable.
@export var flip_flop: BoatMaterial
## An empty juice carton.
@export var juice_carton: BoatMaterial
## An empty crisp packet. Foil that weighs next to nothing: it rides on
## the skin of the water and goes where the wind sends it.
@export var crisp_packet: BoatMaterial
## A feather off a pigeon. Lighter still.
@export var lost_feather: BoatMaterial

## How much the sun is out at this storm strength, from 0 (gone) to 1 (a sun shower).
## The part kind with this name, or null.
func binder(id: StringName) -> Binder:
	return binders.get(id)


## The name a kind of part goes by in [member parts], or empty.
func part_id(kind: BoatPart) -> StringName:
	var id: Variant = parts.find_key(kind)
	return id if id != null else &""


## The name something to tie with goes by in [member binders], or empty.
func binder_id(tie: Binder) -> StringName:
	var id: Variant = binders.find_key(tie)
	return id if id != null else &""


func part(id: StringName) -> BoatPart:
	return parts.get(id) as BoatPart


func sunshine(storm_strength: float) -> float:
	return 1.0 - smoothstep(sun_out_below, sun_gone_above, storm_strength)
