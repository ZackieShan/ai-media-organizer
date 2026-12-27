<h1 align="center">Rainy Day Regatta Club</h1>

<p align="center">
  Build a boat from twigs, bottle caps and a leaf. See how far it sails through 23 rain gutters and streams.
</p>

<p align="center">
  <a href="https://github.com/ZackieShan/Rainy-day-regatta-club/releases/latest/download/RainyDayRegattaClub-Windows-x64.zip"><img src="docs/download-windows.svg" width="480" alt="Download for Windows x64"></a>
  <br>
  <strong>Windows x64 · v0.2.0 · 119 MB · No installation required</strong>
  <br>
  <a href="https://github.com/ZackieShan/Rainy-day-regatta-club/releases/latest">Release notes</a> ·
  <a href="HOW_TO_PLAY.txt">How to play</a> ·
  <a href="#screenshots">Screenshots</a>
</p>

**To play**, right-click the downloaded ZIP, choose **Extract All**, then open the extracted folder and run **`RainyDayRegattaClub.exe`**. The playtest build is unsigned and needs a GPU with compute shader support.

<p align="center">
  <a href="https://github.com/ZackieShan/Rainy-day-regatta-club/releases/download/v0.1.0/water-preview-4k60.mp4"><img src="docs/gameplay.webp" width="800" alt="A paper boat riding ripples through a woodland stream, a street gutter and Maple Court"></a>
  <br>
  <a href="https://github.com/ZackieShan/Rainy-day-regatta-club/releases/download/v0.1.0/water-preview-4k60.mp4"><strong>Download the 4K gameplay video</strong></a> · 60 FPS · 9 seconds · MP4 · 150 MB
</p>

## Your first run

Choose **Sail** to launch your boat or **Build** to make one at the bench. Once the boat is afloat, the current takes over. Drag to blow into the sail, click to drop a rock in the water, or pull apart a leaf dam to send a wave downstream.

**At the bench**, hold the right mouse button and drag to look around or under the raft. Click a material to place pieces. Choose **Cursor**, press **Esc**, or click the same tool again to put it away. To reinforce a joint, choose **Super glue**, **Sticky tape**, or a spool, then drag across the dots where parts touch. Release to apply.

**On the water**, you can drop a rock up to 12 m away and right-click to pick it back up. Watch for a car or rising water to break a leaf dam. The leaves ride the current downstream. Sailing alerts appear at the bottom of the screen and stay off the bench.

Bring back what survives, mend the hull and try again. Find parts caught in the gutter, keep your favourite boats in the hall of fame and clear ten courses to unlock the gutter maker.

Press **F4** to cycle graphics modes, **F11** to toggle fullscreen and **Esc** to pause. Try **Balanced** for smoother play at 4K.

## Screenshots

Open any screenshot at full 4K resolution.

| Reinforce the raft with super glue | Catch the wind on Our Street |
| :---: | :---: |
| [![Angled raft with super glue selected and a row of highlighted joints](docs/boat-builder-4k.jpg)](docs/boat-builder-4k.jpg) | [![The raft sailing beside a wet curb with the speed and distance gauges visible](docs/leaf-sail-4k.jpg)](docs/leaf-sail-4k.jpg) |
| **Ride the stream in the woods** | **Follow the valley gutter on Maple Court** |
| [![Rain rings and rocky shallows in the wooded stream](docs/water-4k.jpg)](docs/water-4k.jpg) | [![A paper boat floating past lawns on Maple Court](docs/valley-4k.jpg)](docs/valley-4k.jpg) |

| **A broken branch in the shallows** | **The road continues past the finish** |
| :---: | :---: |
| [![Fallen branch resting across the gutter](docs/branch-4k.jpg)](docs/branch-4k.jpg) | [![Sidewalks and houses continuing past the storm drain](docs/drain-4k.jpg)](docs/drain-4k.jpg) |

[Controls](#controls) · [Course guide](#the-gutters) · [Boat building](#building-a-boat) · [Water physics](#water-and-scale) · [Run from source](#how-to-run)

## Reusing the water engine

[Rillwake](https://github.com/ZackieShan/Rillwake) contains the solver, wind
field, surface renderer, sampling API, standalone demo and regression checks.
This copy matches [v0.1.0](https://github.com/ZackieShan/Rillwake/releases/tag/v0.1.0).
The [integration guide](addons/regatta_water/README.md) explains how to reuse it.
Only the contents of `addons/regatta_water/` are covered by its MIT license.
The [water and wind audit](WATER_AUDIT.md) records measurements and open issues.

## How to run

1. Install Godot 4.8 or newer (standard build, not .NET).
2. Open Godot, choose Import, and pick `project.godot` in this folder.
3. Press F5.

The water simulation runs on the graphics card and needs the Forward+
renderer (the project's default) or the Mobile renderer. On the
Compatibility renderer the game still runs, but the water is frozen as a
steady flow and the readout says so.

### Graphics and frame rate

Press **F4** on the street to cycle graphics modes. To choose a mode on
startup, set the environment variable `REGATTA_RENDER` before launching.

| Mode | 3D at 4K output | Rendering |
| --- | --- | --- |
| `native` (default) | 3840 × 2160 | FXAA and the water's own local reflections |
| `balanced` | 2688 × 1512 on streets, 2304 × 1296 on streams | FSR, full-resolution interface, shorter shadow range on streams |
| `cinematic` | 3840 × 2160 | 2× MSAA, depth of field, ambient occlusion, glow and extra scene reflections |

All modes run the same 120 Hz physics. Use Balanced for more margin on
a 60 Hz display. To measure the game on your GPU, run

```sh
godot --windowed --resolution 3840x2160 --disable-vsync --fixed-fps 60 -s tools/render_check.gd -- 480 0.61
```

The arguments set the number of measured frames and the storm strength.
The benchmark fixes simulation time and measures actual elapsed time.
See the [audit](WATER_AUDIT.md) for test conditions and frame times.

### A build to hand to someone

`export_presets.cfg` has one preset, Windows Desktop, which makes a single
`RainyDayRegattaClub.exe` with the game's files inside it. In the editor: Project,
Export, Export Project (it offers to download the export templates the
first time). From the command line, with the templates installed:

    godot --headless --path . --export-release "Windows Desktop" build/RainyDayRegattaClub.exe

`build/` is not kept in git. `HOW_TO_PLAY.txt` in this folder is a one-page
sheet to hand over with the build.

## Controls

You never steer the boat. You are a kid crouched beside the gutter, and there
are only two ways to change where the boat goes: blow on it, or change the
water's path by putting things in it.

| Input | What it does |
| --- | --- |
| Press and drag | Blow. The breath starts where you pressed and blows toward where you drag, for as long as you hold and have air. It keeps pace with you as you run beside the boat |
| Click on the gutter or the road's edge | Set a rock down. The water piles up in front of it, parts, and runs faster down its flanks. A row of rocks is a dam: the gutter backs up behind it and spills round the end |
| Right-click a rock | Pick it up without placing another rock if you miss. Left-click also works |
| Click on the leaf dam | Pull it apart. The pool behind it goes all at once and a surge runs down the gutter |
| Click on the fire hydrant | Open it, or shut it |
| Click on a part with a tag over it | Pick it out of the water. It is yours for good (see Prizes and finds) |
| Click your stranded boat, or N | Lift it back into the water. It costs you (see Stranded, below) |
| R | Gather all your rocks. Whatever they were holding back lets go |
| Space | During a run or at the report: go back to the bench. Rocks stay where you put them |

A lungful lasts three seconds and takes two to get back. You have twelve rocks.
Start blowing within 1.6 m. You can place a rock up to 12 m from the camera.
A see-through rock previews where it will land.

The game runs fullscreen with a big pointer that cannot leave the window.
The first time out, a line at the bottom says how to blow, and then how to
set a rock.

At the build bench:

| Input | What it does |
| --- | --- |
| The pictures along the bottom | Pick the kind of part to set down. Each shows how many are left in your pocket, and its rarity if it is not common. Kinds you have never had share one greyed button. With more kinds than fit in two rows, More parts turns the page |
| Hold right mouse button and drag | Orbit and tilt the view. Drag down further to lift the boat and see underneath. Use **From above** to return to the mat |
| Cursor, Esc, or click the selected tool again | Put away the material or attachment tool. Esc during a stroke cancels it |
| Drag to attach | Choose a bottle, roll or spool. Click one joint or drag across several. Gold marks the stroke, blue marks joints already treated with this tool. Release to apply |
| Move over the cutting mat | A ghost of the part shows where it would go |
| Click with a part selected | Place one on the mat or stack it on another part |
| Drag a part with Cursor | Move it to the top of the pile. It keeps custom bindings where the same parts still touch |
| Turn, or the mouse wheel, or Q and E | Turn the part last touched an eighth of a turn on the mat |
| Roll, or R | Roll it a quarter turn about its own length: onto its side, then upside down, then onto its other side. A bottle cap rolled twice is mouth down |
| Tip, or F | Tip it a quarter turn end over end: a twig tipped once stands on its end like a mast. With Turn and Roll, that is every way a part can lie |
| Show me | Lay out a plan to copy: a raft, a cap boat, a float boat, a twin raft. Each part is a flat shape with its number, the next one yellow. Click the yellow shape and the part goes there. Press again for the next plan, and once more to put it away |
| Put it back, or Delete, or drag it off the mat | Put it back in your pocket |
| Left, Right, or the arrow keys | Turn the mat round to see the boat from another side |
| From the side | Tip the view down to look at the boat side on, and back |
| Click a red outline | Put a new part where one was lost |
| Space, or Launch | Put the boat in the water |
| Keep it | Name the boat and put it in your hall of fame (see The hall of fame) |
| Origami book | Open the origami book: fold something from a sheet of paper and launch it (see The origami book) |
| P | Fold a plain paper boat and launch it straight away |
| Start again | Clear the mat |
| Club | Go to the front page |

The boat is built on a green cutting mat with a centimetre grid, dark
enough that pale twigs, paper and string all stand out against it. The
front of the boat is marked on it with an arrow. One line at the bottom
says what to do next, and a tag by the heading says whether the boat will
float.

| Key | What it does |
| --- | --- |
| Esc | Clear a bench selection first. With no selection, open the pause menu |
| F11 | Toggle fullscreen |
| F4 | Cycle Native, Balanced and Cinematic graphics |
| F3 | Show or hide the line of numbers for tuning by |

Debug keys, for feeling out the water:

| Key | What it does |
| --- | --- |
| Up / Down | Step the storm up or down and hold it there |
| T | Hold the storm clock, or set it running again |
| F1 | Show or hide the flow arrows |
| [ and ] | Go to the gutter before or after, opened or not |

## A run

It is a stormy day, seen from a child's height. The storm lasts three
minutes. It starts as a sun shower, with warm light, glints on the water and
a rainbow down the street. It builds to a downpour under swollen grey clouds,
with lightning at its height, and eases off until the sun is back.
The game opens on the club's front page: Sail puts the boat on your bench
in the water, Build goes to the bench, Gutters is a page with a card for
each street, and Make a gutter is a page for designing your own. The
build bench is a flattened cardboard box on the sidewalk
by the top of the block, with a small raft already laid out. Change it or
clear it and build your own, then launch it and follow it down the block.
The storm clock waits while you build. The drain is the finish, and the street continues beyond it. A run ends when the boat sinks,
strands or goes down the storm drain at the end of the block. Then the
report tells you how it went, and Space takes what is left of the boat back
to the bench. Once the rain has stopped, Space starts a new day with a full
pocket.

## Wind, the hydrant and the burst main

- **Wind.** A light wind blows all the time. It sets out down the street
  and slowly swings round.
  Gusts come over it from any quarter, stronger and more often the harder
  it storms. Each is a front that sweeps across the street, so you can see
  it coming: leaves skitter along the ground ahead of it and the rain
  leans over in it. The wind pushes on whatever stands above the water, so
  a leaf sail that was a help in a breath can run the boat onto the
  shallows in a gust. See "Wind" under "Water and scale" for how it works.
- **The fire hydrant.** Its cap does not hold. Partway through the storm
  it lets go for about twenty seconds and throws six litres a second over
  the curb into the channel. A boat coming down on it is stopped and
  thrown out into the road. Click the hydrant to open or shut it yourself.
- **The burst water main.** Out in the road the asphalt has heaved up and
  water wells out of the break, storm or no storm. It runs down the camber
  into the gutter as a wide shallow sheet from the road side.

Our street has the hydrant, the hill has the burst main and the strongest
gusts, and the bottom road has both.

## The gutters

There are twenty-three gutters. Our street is always the first. The rest
are mixed: streets, valley gutters and streams follow one another in no
grouping, and get harder on the whole as they go. Getting a boat to the end
of one opens the next, and you carry the boat on your bench from one to
the other. What is open is written in your player's book.

To put them in another order, drag them about in the `gutters` list in the
tuning resource. Books keep progress by each gutter's `id`, not by its
place, so nobody loses anything. A book from before the gutters were mixed
is read by the old order (`Profile.OLD_ORDER`) and keeps everything it had
open, with whatever now stands in between.

| | Gutter | Length | Fall | Where it is | What it is like |
| --- | --- | --- | --- | --- | --- |
| 1 | Our street | 40 m | 2.1% | Painted houses behind lawns | A bit of everything, on a gentle slope. The heap of leaves, a fallen branch, the driveway, the storm drain |
| 2 | Maple Court | 37 m | 2% | Houses behind lawns, with trees in the yards | The first valley gutter: no upright curb, only a shallow V of pale concrete with weeds in the joint. One iron grate folded across it drinks about a third of the water. A branch, a heap of leaves, a garden hose. It ends at a grate that has lost its middle bars. Prize: soap |
| 3 | The park road | 65 m | 1.4% | Trees, hedges and benches on wide lawns, no houses | The long one. It winds, and half way down it goes nearly flat for a dozen metres, where the water slows and spreads. More leaves and twigs in the water than anywhere, open ground so the wind gets at a sail, hardly a car |
| 4 | The ditch behind the houses | 35 m | 2.4% | Between garden fences, long grass and nettles | The first stream: a pebble bed with soft banks, dry until it rains. Two bars of stones with a gap in each and a pool below, rocks, a heap of leaves, a branch. It runs away into a pipe under a lane. No cars. Prize: snail |
| 5 | The back alley | 24 m | 4% | Brick walls and board fences close on both sides, bins out, the backs of houses over the top | Short and quick, over in twenty seconds if nothing goes wrong. The walls keep most of the wind out. A downpipe empties the roofs into the gutter near the top, a garbage can has blown over into the gutter and a lump of somebody's wall has come down further on. No cars fit, no leaf dam, no flowers |
| 6 | Car wash Saturday | 40 m | 2.1% | Houses, in the sun | No rain at all. A garden hose at the top where somebody is washing a car on a driveway, and a curb pipe a third of the way down where somebody is draining a pool. Shallow and slow, so a heavy boat grounds. Buckets of water come often. Prize: sponge |
| 7 | The hill | 53 m | 6.3% | Houses again, stepping down the slope | Three times as steep as our street. The water is thin and runs at nearly 2 m/s, well past the speed of its own waves, so it stands up over every crack and stone. A bigger drop off the driveway, three cracks, more gravel, a burst main in the road. Boats get hung up and knocked about |
| 8 | The stream in the woods | 43 m | 3.7% | Trees, ferns, stumps, mossy rocks | Four step pools, rocks in midstream, two logs to sail under and a branch. A boat can get caught circling in a pool: blow it out. Prize: ladybird |
| 9 | The school road | 47 m | 2.6% | Houses, at home time | A car every eight to sixteen seconds, twice as much junk as our street, and the things that happen lean toward what kids drop: balls, bottles, a flip flop, somebody else's paper boat. A leaf dam two thirds of the way down |
| 10 | The quiet close | 40 m | 2.1% | Houses, new and neat | A light rain and no wind at all. No cracks, no pothole, no gravel, no grate: only a low heap of leaves near the bottom. Prize: marble |
| 11 | The bottom road, after dark | 41 m | 0.5% | The same kind of street at dusk: lamps and windows lit, a deep blue sky | Nearly flat. The water is slow, deep and floods right across the road. The leaves dam it from side to side, a hose and a big pipe keep feeding it, the hydrant and a burst main add to it, and a car comes by every ten seconds or so to throw a wave at the curb |
| 12 | The farm lane | 61 m | 2.7% | A lane between rail fences, fields, a barn | The longest bends. A heap of leaves, gravel, a fallen branch, five frogs, and a car about once a run. Rain a little lighter. Prize: bark |
| 13 | The cul-de-sac | 34 m | 1.8% | The same kind of street, in the sun | No rain. A hose and a pool feed the V, and two folded grates take some of it back. Slow boats run out of water. Prize: sugar cube |
| 14 | Under the side street | 35 m | 3.1% | Houses, and a side street that crosses the gutter | The gutter goes through a six metre concrete box under the crossing. It is dark in there, the rain and the wind stay out, the water is squeezed between two walls, and the roof is 20 cm up: a tall mast will not fit. The game follows the boat through from behind |
| 15 | The Roman road | 48 m | 3.1% | An old Roman town: shops, houses, a temple, a fountain | Paved with big uneven stones. Water runs in the joints and the cart ruts and breaks over the proud stones. Three rows of stepping stones to thread. No cars. Prize: candle |
| 16 | Stair street | 41 m | 8% | Houses on the steepest street in town | The street goes down in steps. Five 8 cm waterfalls six metres apart, each with a pool above it and white water at its foot, on a slope steeper than the hill |
| 17 | The dry wash | 43 m | 3.1% | Desert: sand, boulders, grey bushes, quiver trees | A dry river bed. Hardly any rain falls here, but muddy water comes down from the hills in waves. Big boulders in midstream. Prize: toy dinosaur |
| 18 | Main Street | 52 m | 2% | Downtown: brick fronts, parked cars, meters | A car every few seconds. A garbage can, a grate, bricks, a pothole, a hydrant and a burst main. The road is four lanes wide. Prize: foil dish |
| 19 | The flood | 44 m | 1.9% | The main road, under water | Half as deep again as anywhere else in a downpour, with more running in off the road. A hydrant, a burst main, a hose and a big pipe add to it, the leaves dam it right across, and a car comes by every six to twelve seconds |
| 20 | Cedar Hill Drive | 47 m | 6.3% | A steep street of houses | Three folded grates, a branch, a trash can, gravel, a drop and a hard storm, all in one V. Prize: glow stick |
| 21 | The mountain road | 49 m | 9.6% | Pines, boulders, a guard rail, a log cabin | The steepest gutter there is, and it bends. Three cracks, gravel, a branch, a pothole, a 10 cm drop, and runoff from a pipe. Prize: tea light |
| 22 | The big blow | 57 m | 3.5% | Houses, in a gale | Full downpour from the first second to nearly the last, rain driven sideways, gusts every few seconds at twice the usual speed. Leaves, a branch, a garbage can. Prize: balloon |
| 23 | The storm of the year | 73 m | 4.8% | Houses, at night, lamps lit | Everything at once on the longest street: a leaf dam, a seven metre culvert, three waterfalls, the hydrant, a burst main, the hardest wind there is, and thunder and hail far more often than anywhere else |

### Valley gutters

An American suburb often has no upright curb, only a shallow V of concrete.
The curb and pan numbers shape it (`curb_height`, `curb_fillet_height`,
`channel_offset`, `pan_width`). `road_worn` bleaches the road,
`joint_weeds` grows weeds along the joint, and `yard_trees` puts trees on
the lawns. `folded_distances` places up to three iron grates, folded along
the V (`obstacles/folded_grate.gd`). They are real plates with real holes
and a pit below, and `folded_drain` says how much water each takes.

### Streams

`stream_bed` swaps the gutter and the road for the bed and banks of a
stream (`street/stream_bed.gd`). The same numbers shape it, and the
"Stream" group adds bars of stones with pools below them
(`pool_distances`), rocks (`rocks_per_metre`, `rocks_midstream`), logs to
sail under (`log_distances`) and the photographs of the bed and banks. The
water, the boats and the picture all ask the same bed, so a rock that looks
proud is one the water goes round. `scenery/wilds.gd` plants the banks:
"backyard", "woods" or "desert".

### How a gutter ends

`ending` is "curb" (the opening in the curb), "grate" (a folded grate
with its middle bars gone) or "pipe" (a round pipe under a lane,
`obstacles/pipe_end.gd`). Each has its own view from inside.

### Weather is a number

`storm_strength` (under Storm) multiplies the storm's own curve for one
gutter. 0 is a dry day: no rain falls, nothing runs off the road, the
clouds thin out, and the only water is what the hose and the curb pipe
put in. `pipe_steady` makes the curb pipe run at its full flow whatever
the weather, for a pool being drained. Wind is its own set of numbers, so
a gutter can have rain and no wind (The quiet close) or sun and a breeze.
`car_wash` and `pool` stand a car and a bucket on a driveway by the hose,
and a pool on the lawn by the pipe. They are scenery: the hose and the
pipe are the water.

Making your own gutter opens once you have cleared any ten
(`gutters_for_maker`), so adding gutters does not push that further away.

### Places

`setting` says what stands along a street: "houses", "alley", "park",
and now "city" (buildings shoulder to shoulder at the back of the
sidewalk, cars parked along the far curb, parking meters), "country"
(rail fences, trees, hay bales, a mailbox, a barn) and "mountain" (pines,
boulders, a guard rail, a log cabin). `parked_share` and `strewn_per_ten`
say how many cars are parked and how many bales or boulders lie about.
`scenery/scenery.gd` builds each one (`_build_city`, `_build_country`,
`_build_mountain`).

A gutter is data: an entry under Gutters in the tuning resource, with a
name, a path for the curb to follow, the tuning numbers that are different
on that street and a list of things that street does not have. Anything in
the tuning resource can be different on one street: where each thing is,
how wide the road and the lawns are, how long the storm, how often the
cars, how hard the wind, the colour of the sky, whether the lamps are
lit, and how likely each thing that happens is. A new gutter is a new
entry there.

Three numbers decide what a street is. The path sets its length and how
steep it is at each point, and the water is simulated over all of it, so a
street twice as long costs twice as much to run. `setting` (under Street
scenery) picks what stands along it: `houses`, `alley` or `park`. The
after-dark streets are the houses setting with their own sky, sun and lamp
numbers, nothing more.

Two things a street can have that are not on our street:

- **A culvert** (`culvert_distance`, `culvert_length`, `culvert_width`,
  `culvert_height` under Culvert). With a length above zero, a concrete
  box covers the gutter there with a slab over it and a ramp down to the
  road. To the water it is a wall standing out from the curb and a ramp
  the road water has to go round. To a boat it is a low roof and two
  walls. The wind does not blow inside it (a tenth of a draught along it
  is all), the rain is not drawn while the camera is under it, and there
  is no sky light in it: an interior reflection probe gives it the dim
  light that comes in at the two ends. Half way along, a grate lets a
  shaft of light and a curtain of drips down, and something with two
  small eyes watches from the ledge.
- **Steps** (`step_distances`, `step_drop`, `step_approach_length` under
  Driveway dip). Each is a drop like the driveway's: a hump that the
  water pools on, then a short waterfall. The street's own shape is
  built with them in, so the water, the curb and the collision all agree.

## The storm drain

The drain at the bottom of every street is a real opening in the curb.
There is a cast iron hood over the mouth with its bolts, a studded plate
and a round lid in the sidewalk, "DRAINS TO THE CREEK" painted beside
them, and leaves caught at the upstream corner. Behind the mouth the
water pours off a concrete lip in a sheet into a brick catch basin under
the sidewalk, 60 cm down, where it stands dark and foaming and drifts to
the pipe that carries it away. Iron rungs go down the back wall.

When a boat is swallowed, the game looks on from inside the basin: the
boat comes over the lip, drops into the water and is carried round to the
pipe before the report comes up. The basin is lit only by the daylight
that comes in at the mouth. How long the drop and the drift take are
`drain_fall_time` and `drain_drift_time` under Storm drain.

## Building a boat

Everything is small and at its real size and weight. The bow is at the top
of the cardboard.

| Part | Size | Weight | What it is good for |
| --- | --- | --- | --- |
| Twig | 9 cm long, 7 mm thick | 2.1 g | The logs of a raft. Floats well, soaks slowly |
| Matchstick | 4.5 cm long | 0.1 g | Rails, spars and trim. Weak, and easily torn off |
| Lolly stick | 11.4 cm by 1 cm | 1.3 g | Cross pieces. The strongest part, so it ties a raft together |
| Bottle cap | 3 cm across | 2.2 g | A little hull by itself. Carries the most for its weight until a wave comes over the rim, then it fills and carries almost nothing |
| Cork | 4 cm long | 3.6 g | Lots of float in a small space |
| Leaf sail | 7 cm tall | 0.6 g | Catches your breath and the wind. Top heavy and weak |

Any part can be set down six ways: as it comes, upside down, on either
side, or stood on either end. Turn spins it on the mat, Roll and Tip
change which way up it is, and the three together reach every way a
thing can lie. A sail has to stand, so it only turns. How a part lies
is how it floats: a twig stood on end is a mast that catches wind, a
plank on its edge is a keel, and a bottle cap behaves differently each
way up.

| A bottle cap, walnut shell, jar lid or foil dish | What it does |
| --- | --- |
| Mouth up | A little hull. It carries a lot until a wave comes over the rim, then it fills |
| Mouth down | Holds its air like a diving bell, and floats on it, until the boat leans far enough to let the air out |
| On its edge | The water walks straight in |
| Glued shut | Stuck mouth to mouth onto another cap with super glue, or with something glued over the mouth, the air cannot get out or the water in. It cannot fill, whichever way up the boat ends. Two caps glued rim to rim make a float. String does not seal: only glue is watertight |

The bench says "Glued shut" when a part in hand is sealed, and the
report counts it under "What you found out". The float boat plan under
Show me builds three such floats and a deck across them.

Parts that touch or cross are tied together, and a part set down later
lies on top of the ones it crosses. A part is tied to what it touches,
and through anything as thin as a lolly stick, but not to the bottom of
a stack it only sits on top of. Fresh joints use butcher’s twine while
supplies last. Guided plans can also use glue. Each joint can be changed
independently, including on a single stick that crosses several others.

A stroke snaps to the joints it crosses. Empty space costs nothing.
Each joint uses one binding and adds its weight to the boat. Switching
materials returns the previous binding to your supplies. Your choices
travel with the boat into the water and are saved with it.

| Tie with | Weight of one lashing | What it is like |
| --- | --- | --- |
| Fishing line | 0.03 g | Light and strong, but slippery: its knots work loose easily |
| Butcher's twine | 0.12 g | Grips well, so it takes a lot to work loose. Cotton, so it soaks up its own weight in water |
| Yo-yo string | 0.25 g | The strongest string and the heaviest. Only one yo-yo's worth |
| Sticky tape | 0.04 g | Stuck, not tied. Holds firmly while it is dry and never works loose, but water gets under it: a join that is under water peels in about twelve seconds, and rain, spray and wet wood get there in the end. Thirty strips |
| Super glue | 0.05 g | Strongest of all. It never works loose and water cannot pull it off. It goes only if a hard knock snaps it, or if what it is stuck to gives way: wet paper tears, and ice and sugar shrink out of it |

When what you are tying with runs out, the parts still sit where you put
them but are not tied, and the bench says so. The more parts something is lashed to,
the harder it is to knock off. The bench tells you the weight, how much the
boat can carry before it goes under, and whether any bit is not tied to the
rest. You can use every part in your pocket, so a raft can be as big as the
cardboard.

In the water the boat is one body made of all its parts. Each part floats
by what it really weighs and how much water it really pushes aside, so a
raft that is heavy at one end sits low at that end. Wood soaks up water as
it goes and gets heavier.

## Stranded

A boat left high and dry (washed onto the sidewalk, grounded on the
gravel, hung on a crack in a trickle) no longer ends the run. Click it, or
press N, and the kid lifts it back into the channel beside where it lay.
There are three lifts to a run, and each has a price: five seconds on the
clock, and fingers that work the worst held part loose (a paper boat gets
soggier in the hand instead). The report says how many lifts it took.
Space leaves the boat where it lies and ends the run.

Only string works loose in the hand. A boat that is all tape or glue
comes out of a lift as it went in.

## Damage and the report

Nothing comes off a boat without a cause. What is tied or stuck on stays
on through ordinary sailing, the drop into the water, and the bumps of a
gentle gutter: a knock softer than 0.6 m/s is only a bump, and shifts
nothing. What takes a boat apart depends on what holds it together.

String is tied, and knots work loose. A hard knock against something solid
(the curb, a rock, the fallen branch, a brick) lands hardest on the part nearest the
blow, and the rest of the boat feels half of it. A knock near what a part
can take works its knots looser. The first one hard enough to take a sound
part off leaves it loose instead: it hangs askew, further the looser it
gets, and the game says it is coming loose. The next hard knock takes it
off. Water tearing at one part harder than at the rest (a hydrant or a hose
pouring on it, the foot of a fall) does the same work slowly: it cannot
take a sound lashing off, but while it keeps pulling the knots get looser,
and when they are undone the part goes. A boat that has just been set
down in a current, or let go by a rock, lags the water all of a piece, and
that pulls at nothing.

Sticky tape does not work loose. It holds until the join is wet. A taped
join gets wet under water (soaked in twelve seconds), under falling water,
slowly in the rain (four minutes of the heaviest), from spray when it is
close to the waterline, and from wet things it is stuck to. Its hold
falls as it gets wetter, the game says when it is going soggy, and when it
is soaked it peels off. A parasol or a sail close by keeps most of the rain
off it. So tape is fine for what rides high and dry, and hopeless for a
deck that is awash.

Super glue sets hard. Water does not pull it off and it never works loose.
A glued part comes off only if it takes a knock hard enough to snap the
glue, about two and a half times what the same part takes tied with
twine, or if what it is glued to gives way.

Whatever holds it, a lashing is only as good as what it is holding. Paper
gets weaker as it soaks and, soaked right through, tears away from glue,
tape and string alike ("The glue held. The paper did not."). An ice cube,
a sugar cube or a sliver of soap slips out of its lashings once two
thirds of it is gone.

A part that goes floats away with whatever was held on only by it, and the
biggest piece left is still your boat. The report says for each lost part
whether it was knocked off, came unstuck, slipped its knots, tore away
wet, shrank out of its lashing or snapped off at the glue, and "What you
found out" says what that teaches. The numbers are in the tuning
resource under Ship building, How lashings let go, and on each binder.

At the end of a run the report lists how far the boat got and how fast,
what was lost, where, and whether it was knocked off or torn off by the
water, what was damaged but held (worked loose, swamped, soaked), what did
well, and what to do before the next run. Beside it is the boat as you laid
it out, each part coloured by what became of it.

Back at the bench the boat is as the run left it. Lost parts are red
outlines: click one to put a new part there. Parts lost are gone from your
pocket until the next day. Parts that worked loose are yellow and stay
weak until you pick them up and set them down again.

While the boat is out, the HUD shows it part by part: a round green mark
for a part that is sound, a half-filled one for a part that has worked
loose, a diamond for one that is full of water and an empty square for one
that is gone, with the count in words beside them. On the boat itself a
loose part hangs askew, a swamped cap has water in it, a part that tears
off goes with a splash, and a line says which part it was. A boat that
sinks is watched going under before the report comes up.

## Prizes and finds

Parts are not all alike. Some come by the pocketful every day and never
run out for long. The rest are kept for good and counted: you have as
many as you have won, found or been given, a boat on the bench or in the
hall of fame holds the ones built into it, and one that is torn off and
floats away is gone. Each kind has a rarity, shown on its button on the
bench:

| Rarity | Kinds | How they come |
| --- | --- | --- |
| Common | Twig, matchstick, lolly stick, bottle cap, leaf sail, paper, paper sail, army man | A pocketful every day (two army men) |
| Common, from the kitchen | Tissue paper, ice cube, sugar cube, sponge, soap sliver, foil dish, birthday candle, balloon, tea light | A few every day, once your rank lets you raid the kitchen for them |
| Uncommon | Cork, straw, crayon, pencil, marble, bark, snail, ladybird | Prizes, and the commonest finds |
| Rare | Walnut shell, feather, jar lid, ping-pong ball, toy dinosaur, glow stick | Prizes, and one find in ten or so |
| Super rare | Balsa plank, paper parasol | Prizes, and once in a long while a find |

Each gutter has a prize, won the first time a boat you built reaches its
storm drain:

| Gutter | Prize | What it is |
| --- | --- | --- |
| Our street | 3 corks | Lots of float in a small space |
| The back alley | 6 straws | A stick as long as a lolly stick that weighs a third as much and never soaks |
| The park road | 4 walnut shells | A little hull, bigger than a bottle cap. Fills if a wave comes over the rim |
| The hill | 2 feathers | A sail half as big again as a leaf at a third of the weight. Weak, and it soaks fast |
| The bottom road | 3 balsa planks | A deck: 15 cm by 3 cm, as light as a twig and the strongest part there is |
| The school road | 3 crayons | A wax stick. Heavier than a twig, never soaks |
| Under the side street | 2 pencils | A long straight spar, the longest stick there is |
| Stair street | A jar lid | A wide, shallow metal hull. Heavy, and very hard to tip |
| The flood | 2 ping-pong balls | The most float for its weight of anything |
| The storm of the year | A paper parasol | The biggest sail there is, made of paper, so the wet climbs it |

Reaching a drain you have reached before can still bring something: more
often than not a kid from the street gives you a part, picked by rarity.

Two parts are also caught somewhere down every gutter at the start of each
run, each with a paper tag over it. Sail within a hand's width of one, or
click it, and it is yours. Kinds you have never had turn up three times as
often. Everything you have is written in your player's book.

A part is data, like a boat material: an entry under Parts in the tuning
resource. `from_the_start` says whether it is in the pocket on the first
day, `comes_daily` whether it comes every day once you know it, `rarity`
and `find_chance` how often it turns up, and a gutter's `prize` names the
part it gives.

## Players, street cred and ranks

The front page asks who is playing the first time, and the Players page
lets anyone add themselves or switch. Each player has a book of their
own, one small file under `user://players/`, holding their street cred,
which gutters they have opened and cleared and their best time on each,
every part they own, the boat on their bench, their hall of fame, the
gutter they made and which theme they like. The boat on the bench is in
the book too, loose lashings and all, and is back on the mat next time.
Close the game in the middle of a run and the book has what was left of
the boat: a part that floated away is gone. It is written after every
run and when the game closes.

A boat that reaches the storm drain earns street cred: half a point for
every metre of gutter, less if parts were lost on the way (a boat that
arrives with half its parts earns three quarters), a quarter more for each
gutter further down the list, two points off for every time it was lifted
back in, and twenty on top the first time you clear a street. The report
says how much the run earned and how far off the next rank is.

| Street cred | Rank | You may raid the kitchen for |
| --- | --- | --- |
| 0 | Puddle jumper | |
| 30 | Deck hand | Tissue paper, birthday candles |
| 70 | Bosun | Ice cubes, a balloon |
| 120 | Skipper | Sugar cubes |
| 190 | Captain | A sponge, a tea light |
| 280 | Commodore | Soap slivers |
| 400 | Admiral of the gutter | Foil dishes |

The numbers are under Street cred in the tuning resource.

## Things that change in the water

Some parts do not stay as they were once they are wet, and finding out
how is the point of them. The bench asks "What will the water do to it?"
and the report says what happened, under "Changed in the water", and what
it means, under "What you found out".

| Part | What the water does | What the report says you found out |
| --- | --- | --- |
| Paper, paper sail, paper parasol | It goes dark where it touches the water, the dark climbs through it, and it gets heavier and weaker as it does. Paper tied to something wet soaks from there too. The folded paper boat does the same from its waterline up | Paper drinks water. The wet climbs through it, and it gets heavy and weak |
| Tissue paper | Soaks through in about two seconds and falls into a grey clump that weighs eight times what the sheet did | Tissue paper is made to fall apart in water |
| Ice cube | Melts away in about forty seconds afloat, faster the faster the water is going past it, and far slower out of the water. The boat gets lighter and rides higher as it goes | Ice melts faster in moving water than in still air |
| Sugar cube | Dissolves in about twelve seconds, quicker when stirred | Sugar dissolves. It is still there, spread through the water where you cannot see it |
| Sponge | Takes in twelve times its weight | A sponge is mostly air. As water takes the place of the air, it gets heavy |
| Soap sliver | Pushes the boat along from wherever it is stuck on, hardest when new, until it is used up in half a minute | Soap breaks the skin on the water behind the boat, and the skin in front pulls it along |
| Foil dish | Floats, though foil is metal | Foil sinks as a ball but floats as a dish. Shape decides how much water it pushes aside |
| Ping-pong ball | Holds up far more than it weighs | A ball full of air pushes aside far more water than it weighs |
| Crayon | Nothing at all | Wax keeps water out |

## Passengers and candles

Some parts are along for the ride, and getting them there is worth
street cred on top of what the voyage earns. A passenger pays its fare
if it is still aboard when the boat reaches the storm drain. A candle
pays if it is still alight. The report lists each one under "Passengers
and candles": stayed aboard, went overboard, stayed alight, or stayed
aboard but went out.

| Part | Fare | What there is to find out |
| --- | --- | --- |
| Army man | 5 | Two come in your pocket from the first day. Standing up, he makes a boat top heavy: give him something wide to stand on |
| Ladybird | 4 | Weighs next to nothing. The smallest raft will carry one |
| Snail | 7 | Holds on with its foot |
| Toy dinosaur | 10 | Heavy. A heavy passenger wants a big boat under it |
| Birthday candle | 4 | Lit when the boat is set down. Rain, spray, a hard gust, a dunking or tipping over puts it out. A sail or parasol within a few centimetres is a roof and keeps most of the rain off, and nothing falls on it under the culvert. Lying down or upside down it is not lit at all |
| Tea light | 6 | Floats in its own little dish, so it can be a boat by itself. It sits low, so the spray finds it sooner |

By day a flame is a small bright teardrop. After dark, on the bottom
road and in the storm of the year, and under the culvert, it lights the
boat and the water round it. So does a glow stick, which pays nothing
but cannot go out.

Three more things to try:

| Part | What it does | What the report says you found out |
| --- | --- | --- |
| Balloon | Let go at launch, it gives one strong push for about a second, away from its neck, and then it is spent. Turn aims it: sideways it shoves the boat at the curb, backwards it is a brake | The air rushes out of the back and the boat goes the other way. Every push has a push back |
| Marble | Sinks on its own. Low in a boat it is ballast | Glass is heavier than water. Low in a boat, its weight helps keep the boat upright |
| Bark | A wide, light hull by itself | Bark is full of tiny pockets of air |

A passenger pays only if it has a boat to ride on, and fares never come
to more than the voyage itself earned.

The numbers are `fare`, `burns` and `jet` on the part, and the group
Candles and passengers in the tuning resource. How bright a flame and a
glow stick are, how far their light reaches and how much shows by day
are under Candle light.

A part that melts or dissolves slips out of its lashings once two thirds
of it is gone (`melt_lets_go`), and floats off to finish melting by
itself, so whatever it was holding together comes apart then. These are
numbers on the part (`wicks`, `clumps`, `melt_rate`, `melt_dry`,
`push`, `lesson`), so a new thing to try is a new part in the tuning
resource.

## The origami book

The bench's Origami book button opens a book of things to fold from one
sheet of paper. Every fold in it is a traditional one, and every step on
the page is the step you do with a real sheet, so a child who folds it
here can fold it at the table.

| Page | From | On the water | Where the page is |
| --- | --- | --- | --- |
| Paper boat | A whole sheet | Rides high, the peak catches the wind. Folds lock fairly well | In the book from the start |
| Paper hat | A whole sheet | Set down on its brim, riding on the air caught under it. Tall, light and tippy, and its folds are the first to go | Caught in gutter 1 |
| Paper cup | A square | Tall and narrow: keeps a lot of water out, and a gust or a knock can put it on its side | Caught in gutter 3 |
| Paper box | A square | Square, straight sided, very hard to tip. Its folds tuck into each other and hold the longest | Caught in gutter 5 |
| Sampan | A square | Long and low with a deck over each end. Steady, and the wind hardly finds it | Caught in gutter 7 |

A page you do not have shows as a torn stub that says which gutter it is
caught in. The torn page floats in the same place every run, about six
tenths of the way down, with a "Torn page" tag over it: sail into it or
click it, and the fold is in the book for good.

**Folding.** Each step shows the paper as it lies, the fold line dashed,
an arrow, a yellow corner and a ring. Drag the corner to the ring and the
paper folds over as you drag. Let go past half way and it finishes. A
click on the paper, or Show me, does the step for you, which is how a
small child gets through. A crease that is opened again folds, presses
and opens. Steps no flat picture can show (opening a hat into a square,
pulling the boat open, turning the sampan inside out, standing the box's
walls up) show the shape before and after with arrows for where to pull.
The white side of the paper and the blue side are its two faces, as in a
printed origami book.

**Fold along.** With the switch on (it starts on), the book stops after
every step and waits for Next, so that you can do the step with your own
paper first. With it off, it goes straight on.

**After the first time.** A fold you have done all the way through has a
Launch button on the contents page, and Steps to see it again. Save page
writes the whole fold, every step with its sentence, as one picture the
size of a sheet of printer paper into your Pictures folder, to print.

**Paper on the water.** A folded sheet floats well: a few grams of paper
keeps tens of grams of water out. It does not last. Each part of the hull
soaks by itself, fastest where it sits deepest and where water comes over
the side, and the wet spreads through the sheet from there. Wet paper
forgets its creases: once a part of the hull is wet enough its folds let
go, its wall sags outward and lies down, and it keeps less water out. So
a paper boat lists toward its wettest side, ships water there, and that
side soaks faster still. The game says so as it happens ("A fold is
coming undone.", "The paper is opening out.", "It is a flat sheet now."),
and at the end of the run it says how soaked the paper was, whether the
folds held, and what that fold shows. A fold whose layers lock each other
holds for longer: that is each page's `locks` number.

The numbers are in the tuning resource under Origami (how wet before a
loose fold and a locked fold let go, how far a wall lies down, how fast
the wet spreads, how much soaked paper leaks), and each fold's size,
weight, steadiness, locks and wind catch are in its own entry in `folds`.
The steps of each fold are in `origami/origami_steps.gd`, and the paper
itself (flat pieces stacked on one another, folded by turning over
whatever lies on one side of a line) is `origami/paper_sheet.gd`, so the
pictures on the page come from really folding the sheet, not from
drawings.

## The hall of fame

"Keep it" on the bench names the boat and puts it in your hall of fame:
a puddle on the pavement where every boat you have kept floats in the
rain with a paper name tag over it. There is room for twelve. Click one
to see what it is made of, how many voyages it has made, how many drains
it has reached, its best time and the street cred it has earned. From
there you can sail it again as it is (what the gutter does to it is
written back to it), take it to the bench to change it, rename it, or
hold the button to scrap it. Scrapping gives back every part in it that
is kept for good, and a boat that has reached the drain gives a bonus
part for every two drains, three at most.

## Sails, parasols and passengers in the wind

Everything standing on the boat leans on its foot by the force the wind
puts on it: a sail bellies out downwind and flaps when the wind runs
along it, a feather trembles, a parasol leans and shivers, a flame leans
over. The lean feeds back. A leaning sail spills wind and pushes lower
down, so the boat heels and turns differently than with a stiff one.
Past set wind speeds things give way. A paper parasol blows inside out
at 2.8 m/s and then catches less than half the wind and keeps no rain
off a candle. Paper tears at 6 m/s dry and 3 m/s wet through, and the
torn piece flies off, lands, soaks and drifts. A sail is pulled out of
its lashings when the push passes what they hold. A loose passenger is
pushed over, and a candle that falls goes out. The kid's breath counts
as wind: from 12 cm it leans a parasol 17 degrees, from 5 cm it turns it
inside out. Each of these shows a line on screen ("The paper parasol
blew inside out.", "The wind tore the paper sail.", "The army man fell
over.") and a line with a lesson in the report under "Changed in the
water". The numbers are in the "Sails and parasols" group of
`tuning/tuning.gd`, and the model is in `boat/part_motion.gd`.

Measured with real water, wind from astern:

| Wind at the part | Parasol | Paper sail | Leaf sail | Feather |
| --- | --- | --- | --- | --- |
| 0.7 m/s | 1° | 2° | 1° | 3° |
| 1.7 m/s | 4° | 11° | 7° | 14° |
| 2.7 m/s | 17° | 25° | 16° | 31° |
| 3.7 m/s | inside out, 8° | 39° | 28° | 46° |
| 4.7 m/s | 13° | 51° | 39° | 55° |

In a rising wind the feather was taken at 5.2 m/s, the paper sail at
5.7, a dry parasol tore at 6.2 and the leaf sail was taken at 6.8. Loose
passengers: the birthday candle fell and went out at 3.8 m/s, the army
man at 5.2, and the dinosaur stood through 7. Natural gusts at parasol
height rarely pass 2.8 m/s on the calmer gutters, so there a flip mostly
comes from the breath or the biggest gust.

## The wind in the world

The world moves with the weather. One wind blows over the whole street,
and everything light reads it: trees, hedges, grass and flowers lean and
shake harder as a gust passes, dead leaves on the road shiver, skitter
and pile against the curb, and a leaf or a crisp packet on the water
lifts at its windward edge, flips, or takes off and comes down somewhere
else. Wet things are heavier. Rain soaks a leaf where it lies, so late in
a storm only fresh leaves and foil still fly. A leaf can land on your
boat and ride along until the next gust. The kid's breath is the same
air, so it does all of this up close. Finds caught in the water tip to
the slope of the water under them and swing with its speed. The numbers
are in the Flutter group of `tuning/tuning.gd`.

Measured with real water: in calm air (about 1 m/s) a floating leaf's
edge lifts at most 1.3 degrees and nothing takes off. In a 12 m/s gust
its edge lifts about 10 degrees, leaves take off and stay up for one to
four seconds and come down as much as 10 m away, and up to 57 of the 70
road leaves are on the move at once. The whole of it costs under a
millisecond a frame.

## Things that happen

Every so often while a boat is out, something happens on the street. Which
thing, and when, is down to chance, so no two runs are the same:

| | What happens |
| --- | --- |
| A car | Comes down the road and throws a wave at the curb |
| A wave | Someone upstream empties a bucket: 14 litres land in the gutter behind the boat and run down on it |
| A cloudburst | The rain comes down a third harder for nine seconds, and the gutter rises with it |
| A flurry | A hard gust from any quarter, and four twigs blown into the water ahead |
| A ball | Rolls in off the road just ahead and across the channel |
| A duck | A rubber one, dropped in ahead |
| The hydrant | Lets go early, for half its usual time |
| Somebody's paper boat | Let go just behind yours, folded from coloured paper. It rides the same water, soaks like yours and goes under in the end. Race it |
| Leaves | Seven big leaves come down on the water ahead. Enough of them make a dam |
| Thunder | A very near strike. The thunder is there within two seconds and shakes the water and the boat, the wind arrives with it at nearly twice what the storm could manage, and it rains a quarter harder for seven seconds. Only in heavy rain |
| A bottle | A plastic bottle drops in behind the boat, going faster than the water |
| Hail | Five seconds of hailstones round the boat. Each one throws up a ring, and the ones that land on the boat knock it. Only in heavy rain |
| A flip flop | Slides in off the road ahead: a slab of foam wide enough to block half the gutter |
| The sun | A break in the clouds: the rain eases for twelve seconds and the rainbow comes out |

Each goes through the same water, wind and junk as everything else, so
what it does to the boat is whatever that does. A short line on the HUD
says what has started. How long between them, and how likely each is, are
under "Things that happen" in the tuning resource, and a street can have
its own. Things come thicker the harder it rains.

## Make a gutter

A tile on the front page, shut until you have cleared any ten of the
club's gutters. Pick how long the gutter is (20, 36 or
56 m), how steep, whether it is straight, has one bend or wiggles, which
of the club's streets it looks like, and how hard it rains. The gutter is
drawn from above. Press a thing in the tray under it to drop it into the
biggest gap, drag it along the gutter to move it, and press it again or
drag it out to take it away: leaves, a branch, bricks, a trash can, a
driveway, gravel, a
pothole, two cracks, a hose, a downspout, a grate, the hydrant and a burst
pipe. Cars, frogs and junk are switches. Sail it puts the boat on your
bench straight into it.

The page makes a gutter exactly like the club's own (a path, the numbers
that differ and the things it does without), so anything a made gutter
does, a gutter in the tuning resource can do too. What was made is kept
in your player's book.

## The block

Nothing on the block tells the water what to do. Each thing only changes
the ground the water runs over, or adds water, or takes it away, and the
simulation works out the rest. From the top of the block to the storm drain:

| Where | What | What it is to the water | What the water does about it |
| --- | --- | --- | --- |
| 5.5 m | Gravel bar | A raised, lumpy, rough patch of bed | Slows and deepens into a pool over the bar, then breaks back into fast water. In thin water it threads between the stones and a boat grounds |
| 9 m | Crack | A heaved lip, pitted concrete, and a slot that drinks water | Trips into small standing waves, and runs thinner below |
| 12 m | Leaf dam | A wall with a ragged top | Backs up into a deep still pool right across the road, until it finds a way over or round. Click to release the pool, or let a passing tyre, its spray or sustained water pressure break the dam. The leaves drift or strand along the banks |
| 15 m | Garden hose | Water poured in, whatever the weather | Spreads out from where it lands and pushes out from the curb |
| 18 m | Pothole | A broken hole in the gutter, 1.2 m long, half a metre wide and 5 cm deep, with a ragged edge, a low rim of crumbs heaped on its downstream side and rubble on its floor. No two are the same shape | Fills it and goes slack: at half a storm the water runs in at about 1 m/s and drifts through at 0.3 to 0.6. It spills out over the low places in the rim, and stands up in a wave against the downstream wall when the gutter is running hard. A boat that drops in slows right down and goes round with the pool. In a trickle it is held there, in the last puddle on the street, until more water comes |
| 21 m | Fallen branch | A log lying on the bed with its broken end by the curb, swung round downstream, and twigs the water runs through | Piles up against the log, goes over it where it is deep enough, and squeezes through the gap by the curb |
| 23.6 m | Curb pipe | Roof water poured in, more as the storm grows | As the hose, but far more of it in a downpour |
| 26.5 m | Crack | As above | |
| 30 m | Driveway | A long gentle hump, then a 6 cm break | Slows and pools on the hump, pours over the break as a short waterfall, and stands up white at its foot |
| 33.5 m | Broken grate | A hole that swallows water | Bends toward it from every side and runs thinner below it |
| 38 m | Storm drain | An opening in the curb with a drop behind it | Turns in and pours down. The end of the run |

### What the weather left in the gutter

Three things can lie in the gutter a little way out from the curb
(`obstacles/snag.gd`, tuning group "Branch, bricks and a garbage can"):
a limb broken off a tree, a lump of fallen brickwork with loose bricks
round it, and a garbage can on its side. Our street and the storm have
the branch, the alley has the can and the bricks, and the hill has the
bricks. Each is a few solid pieces. A piece is bed raised under it,
which is all the water knows of it, and a body a boat can hit. The gap
between it and the curb (`snag_gap`) is the chute. A loose brick is 6 cm
high, so a boat rides over it in a deep gutter and grounds on it in a
thin one.

### The pothole

The pothole is one shape, worked out in one place (`Street.pit_depth`), and
three things ask for it: the water, the ground that boats and stones bump
into, and the picture. So what you see is what the water runs over.

- **Its outline** is a round pulled in and out by five waves of different
  sizes, with two or three bites out of it where another piece has broken
  away, and chipped a few centimetres at a time. The seed and where the
  pothole is decide all of it, so every gutter's pothole is its own.
- **Its wall** is steepest at the lip and eases onto the floor. The floor is
  lumpy, not a dish.
- **Its rim** is broken bits heaped just outside the lip, 7 mm high on the
  downstream side and a quarter of that upstream, with gaps in it. Water
  leaving the hole has to climb it, and finds the gaps first.
- **The water** is worked out in cells 4 cm by 2.5 cm. Each cell takes the
  mean of four spots of the hole rather than one, so a round hole is not a
  stack of blocks to the water either. The rubble on the floor is rougher
  than the road (Manning's n of 0.045) and slows what is in the hole.
- **The ground** round the hole is cut into facets 2 to 3 cm across, where
  the rest of the street makes do with half a metre.
- **The picture** is drawn dot by dot from a small map of the hole the
  street makes when it is built (how deep, how broken, how far from the
  edge), so no edge follows the facets. The wall shows the top layer of the
  road, a darker band under it, then gravel and dirt, with silt in the
  lowest places. The road round the hole has cracked into plates. Ninety
  loose stones lie on the floor and where the water has washed them out
  over the rim.

A street made on the make-a-gutter page with no pothole now has whole
ground. Before, the hole was still cut where the pothole would have been.

Every number is in the tuning resource under Pothole: where it is, its
length, width and depth, the seed, how ragged the outline is, how much of
the way in the wall takes, how lumpy the floor is, the height of the rim,
how much of it is upstream and how far out it reaches, the thickness of
the top layer of the road, the roughness of the floor and the number of
loose stones.

Measured, with real water (the water needs about 25 seconds to get from the
top of our street down to the pothole after the storm changes):

| Where | Storm | Upstream of the hole | In the hole | Just below it |
| --- | --- | --- | --- | --- |
| Our street | 0.12 | 6 to 10 mm deep, 0.3 m/s | 5 to 6 cm deep, 0.01 to 0.06 m/s | 4 to 7 mm, 0.3 m/s |
| Our street | 0.9 | 4 to 5 cm, 1.0 to 1.4 m/s | 9 to 12 cm, 0.3 to 0.6 m/s | 3 to 5 cm, 0.8 to 1.0 m/s |
| The back alley | 0.15 | 7 to 11 mm, 0.45 m/s | 4 to 5 cm, 0.03 to 0.1 m/s | 2 to 4 mm, 0.2 m/s |
| The hill | 0.9 | 5 cm, 1.8 to 1.9 m/s | 7 to 14 cm, deepest in a standing wave against the downstream wall, where it slows to 0.8 m/s | 4 to 6 cm, 1.65 m/s |

A paper boat on our street at 0.9 comes to the hole at 1.1 m/s, takes three
and a half seconds to drift across it at 0.2, and leaves at 0.5. A float
boat set in the hole at 0.12 stays there, going slowly round. When the
storm rises to 0.9 it is carried out about twenty seconds later, when the
new water arrives, and sails on. On the hill at 0.9 a float boat is thrown
over in the wave at the downstream wall. It was before this change too.

And one thing that moves:

| What | What it is to the water | What the water does about it |
| --- | --- | --- |
| A passing car | Its near wheels fling a sheet of fast water at the gutter, more in a downpour than a drizzle, and more the closer to the curb it drives | A wave crosses the gutter, climbs the curb and falls back. It can slam a boat into the curb, wash it up onto the sidewalk, or drag it out onto the road as the wave runs back |

Frogs jumping in make real rings. Junk rides the same water: twigs and
big leaves off the trees, drink cans, paper cups, plastic bottles, juice
cartons, lost rubber balls, a flip flop, now and then a rubber duck or a
paper boat somebody else let go of. Each is made of a material from the
tuning resource, so a sealed bottle rides high and rolls, a leaf weighs
next to nothing and goes where the wind sends it, and the paper boat
soaks and sinks. A few pieces are lying about at the start, and the storm
brings more. It bumps the boat, jams against the leaf dam and the tyre,
and goes down the drain.

The storm changes which of these matter. In a downpour the water is deep and
fast, a car's wave is big enough to put a boat on the sidewalk, and the
trouble is speed, white water and junk. As the rain dies the gutter thins to
a trickle: the gravel, the crack lips and stranded junk become walls, the
cracks and the grate drink what little water is left, and the hose is what
keeps the lower block afloat.

## Tuning

Every tuning number lives in `tuning/tuning.tres`. Open it in the Godot
inspector, change a value, and press F5 again. Each value has a tooltip.
Boats and junk are all materials in that same file (weight, buoyancy,
stability, soak rate), so a new hull material is a new entry there.
The kinds of boat part are in the same file under Ship building (size,
weight, how much water each pushes aside, strength, how many are in the
pocket), with the numbers for lashings, knocks and wrenching beside them.
Set `lightning_brightness` to 0 to turn lightning off. A flash is at most
three strokes, never closer together than 0.36 s, which keeps it under the
three a second advised for people sensitive to flashing light.

No two storms are the same. Each one is drawn as steady rain, squalls or a
thunderstorm (`storm_kinds` are the chances, and some streets have their
own), a little heavier or lighter than usual (`storm_luck`), with squalls
and lulls crossing over the storm curve (`storm_squalls`,
`storm_squall_gap`). The wind runs `wind_lead` seconds ahead of the rain,
so a gust is the warning that a squall is coming. Every lightning strike
is a number of kilometers away: that sets how bright it is, whether the
bolt fills the sky, how long the thunder takes (three seconds a kilometer)
and how hard it shakes the gutter.

## Water and scale

Everything is in real units, at real sizes, so numbers can be checked against
a tape measure and a kitchen scale.

- **The street.** A 15 cm curb, a 60 cm gutter pan and a block about 40 m long.
- **The water is simulated.** The gutter, the edge of the road and a strip of
  sidewalk are a grid of cells 4 cm by 2.5 cm (about 80,000 of them). Each
  holds a depth of water and how fast it is moving along and across the
  street. Each 120 Hz tick is split into smaller steps based on cell size,
  design depth and the speed limit. The shallow water equations move water
  between neighbouring cells. Gravity pulls it down the slope of
  the bed and of its own surface, its momentum carries it on, and the bed
  drags on it by Manning's law (`manning_roughness` 0.016 is broom-finished
  concrete). A limited correction reduces the damping of travelling
  waves. Neighbouring currents exchange momentum across shear layers.
  Pools, backwater behind a dam, the
  surge when a dam goes, the thin fast sheet over a drop and the standing
  wave below it, water finding its way round a rock, and the wash from a
  car all come out of it. The tyre pushes water already on the road.
  Its spray transfers momentum in proportion to the water available. The solver is
  `addons/regatta_water/shallow_water.glsl` and runs on the graphics card.
- **What feeds it.** The storm sets how deep the water comes in at the top of
  the block, from 5 mm in a drizzle to 7 cm in a downpour, and how much runs
  in off the road. On this block that settles to about 0.2 m/s in a drizzle
  and 1.5 m/s in a downpour, shooting flow most of the way down (faster than
  its own waves), which is why anything in its path throws up a standing
  wave.
- **Floating.** Each hull is lifted by the weight of the water it pushes
  aside, so how deep it rides comes from its weight and size alone. The paper
  boat is 15 cm long, weighs 5 g and draws 2 to 5 mm. A drink can weighs 30 g
  and rides high; a twig rides low. Each corner of a hull feels the water
  that is really under it, so a hull tips on a wave and noses down a fall.
- **The slope of the surface.** Water lifts a hull square to its own
  surface, not straight up. On a sloping surface part of that lift is
  sideways, so a boat slides down the face of a wave, is carried off the
  crest of a surge, and can be held in the trough below a fall
  (`surface_slope_push`). It is also why a boat on a steep street runs a
  little faster than the water under it.
- **Drag.** The pull of the current on a hull grows with the square of how
  fast the water slips past it. There are two parts to it. The water rubs
  along the wetted skin (`water_drag`), the same whichever way the hull
  lies. And it has to get round the hull (`form_drag`): a stick broadside
  to the current meets it with its whole length, a stick end on only with
  its end. So which way a boat's sticks lie decides how it tracks, how it
  swings round, and how hard a cross current can hit it.
- **Boats push back on the water.** Each immersed hull point applies pressure
  from its buoyancy and drag from its slip relative to the water (`hold_back`).
  A raft jammed across the channel slows the water under it and leaves slack water in its wake, and
  the water deepens there. Floating junk does the same.
- **Churn.** Real water in a gutter is never smooth: the bed stirs it into
  eddies. How hard is the shear speed, which follows from the same law of
  roughness that holds the current back. Fast, thin water over rough
  concrete churns most; a deep slow pool hardly at all. The eddies are
  about as big as the water is deep, are carried downstream, and jostle
  whatever floats (`turbulence`, `eddy_size`, `eddy_time`).
- **Wind.** The wind is not the same everywhere, nor at every height.
  The speeds in the tuning resource are what you would feel on your face,
  2 m up. Near the ground the wind is far weaker, by the law every wind
  over open ground follows: 4 cm above the water there is under half of
  it, 1 cm above about a quarter (`wind_roughness`). The curb is a wall to
  it. Wind off the sidewalk leaves slack air in the gutter out to about a
  metre from the curb; wind off the road piles up against the curb's face
  (`wind_lee_reach`, `wind_lee_left`). And it is unsteady: flurries a
  couple of metres across ride along on it (`wind_gustiness`).
- **Sails.** The air pushes on every part of a boat that stands out of the
  water, each at its own height. A stick is caught by air crossing it and
  not by air running along it. A leaf sail is a flat plate: square to the
  wind it is pushed straight back, edge on hardly at all, and in between
  it is pushed square to its own face. So how a sail is set matters, a
  tall sail catches much more wind than a low one, and it heels the boat
  over, because the push is up at the sail and not at the waterline.
- **Wind on the water.** A coarse wind grid follows the bends of the street and
  accounts for curb height, stream banks and roof cover. At 30 Hz it samples the same gusts
  as the sails. The water solver computes stress from the difference between
  local wind and current (`wind_on_water`). This grid also drives fine ripples.
- **Breath.** A breath is a jet of air at about 4 m/s that widens and fades
  over 80 cm. It pushes on the side a hull shows above the water, the same
  way drag does, so a paper boat with its peak up catches far more of it
  than a twig lying low.
- **Sinking.** Wet paper gets heavier and lets water in. Fast and broken
  water soaks it sooner. The boat goes down when it weighs more than the
  water it can still push aside.

The readout at the top left shows how deep and how fast the water is under
the boat and how many millimetres the boat draws.

### What is not modelled

So that nobody is misled about what the numbers mean:

- The water is one layer. It has a depth and a speed at each spot, but no
  difference between its top and its bottom, so there are no breaking
  waves, no spray that is real water, and no undertow. Splashes and spray
  are drawn, not simulated.
- Hull pressure displaces water over a finite patch. The grid cannot
  resolve the exact hull shape, separation or a watertight grounding.
- The grid resolves horizontal circulation. Smaller eddies use a
  procedural stream function scaled by bed friction and local vorticity.
- The wind does not know about houses, parked cars or the boat itself.
  The ground, curb and culvert shape it.

## The look

[Stream](docs/water-4k.jpg) · [Street](docs/curb-4k.jpg) · [Valley gutter](docs/valley-4k.jpg) · Native 4K gameplay captures

- The street shader blends photographs of asphalt, concrete and lawn
  with procedural seams, stains and puddles. Rain darkens the road
  and brings out reflections.
- The water is clear rain water. You see the gutter bed through it, bent
  by ripples and stained with depth. Opaque objects reflect in the water
  where the depth buffer can see them. The sky fills in elsewhere.
  Rain lands in spreading rings. Disable `water_reflections` to skip the
  local reflection pass on slower graphics cards.
- Boat parts are bark, bare wood, cork, glossy plastic and a veined leaf,
  and every twig is a different crooked shape.
- The leaf dam is a sodden mat of real leaf shapes.
- Cinematic mode softens the distant street to emphasise the boat’s scale.

- Everything else that was a block is now a model made in Blender: three
  houses with clapboards, porches and windows; a lamp post with a swept
  arm; the fire hydrant with its flanges, bolts and caps; an old tyre with
  a tread; the car and its wheels; a frog; four stones and a pebble for the
  gravel; a drink can, a paper cup, a striped ball and a rubber duck;
  daisies, tulips and tufts of long grass along the lawns. The garden hose
  is a smooth hose with a brass end.

- The sky has two kinds of cloud. Low down are heap clouds, modelled in
  Blender, each with a fuzz of soft puffs so that it has no hard edge.
  High above is a layer that is broken and white in a sun shower and
  closes over, grey and heavy, as the storm builds. That layer is also in
  the sky that wet things mirror, so the water in the gutter shows cloud
  sliding over. Both drift on the wind that is blowing in the street.
- Spray is drops and mist. The hydrant's jet follows the path the water
  really takes, tears into ropes and drops on the way, and throws up a
  crown of drops and a cloud of mist where it lands. A car's near wheels
  throw a sheet toward the curb and a tail up behind, bigger the deeper
  the water they meet, and all four lift a mist that hangs behind the car.
  Mist goes where the wind takes it.

Still simple: the kid, who is never seen.

## Art

The look is the diorama: soft rounded shapes, wet glossy surfaces and shallow
focus, so the street reads as a tiny model seen from a child's height. In
the game that is smooth shading, a rounded curb, glassy see-through water
that turns to a mirror at a low angle, wet reflections and focus blur. The
water surface is drawn straight from the simulation: its height, its slope,
ripples carried and rotated by the current, and white water where
fast flows converge. Focus blur is available in Cinematic mode.

### Generated models

The fire hydrant, the rocks the kid sets down, the park bench, the
rubber duck, four passengers (army man, dinosaur, snail, ladybird), the
three houses, the car, the lamp post, the wheelie bin, the pool and the
car-wash bucket of the sunny day, the three city buildings and the
parking meter, the barn, rail fence, hay bale and mailbox, the pine,
boulder, guard rail and log cabin, and the fallen
branch, the lump of brickwork and the garbage can that lie in the gutter
are models made from a written description by Tripo's generator and
fitted in Blender to the size, pivot and facing of the ones they stand
in for. They are in `art/models/tripo/`, and `art/tripo/README.md` says
how each was made, with the descriptions and the fitting script. The
physics is untouched: only what is drawn changed. `generated_models` in
the tuning resource (Street scenery) turns them off, which shows the
plainer Blender and code-built ones and is lighter to draw.

So are the boat parts, the floating junk, the leaves, the frog, the
trees, hedge and flowers, the gravel, the clay pipe mouth, the broken
slabs round a burst main and the manhole cover. `boat/part_look.gd` picks
the model for a part and `boat/generated_part.gdshader` still soaks,
tints and highlights it. Leaves are cards with a picture of a real leaf
shape (`boat/leaf.gdshader`). The frog's skin hangs on bones.

A generated model is one mesh with its paint in its picture, so it has
no "paint" surface to recolour. The car, the bins and the houses take
their colour as a tint over the picture instead: the car and the bin
were asked for in white and pale grey so that the tint is the colour,
and dark glass and black tyres stay dark (the car's hubcaps and lamps
take the tint too). The car is one piece, so its wheels do not turn. The
bungalow's lit windows are a glow map made when it was fitted, from the
warm bright parts of its picture, and the picture keeps dark glass
there, so the scenery can turn its lamps on and off. The lamp post has
no lens, so a bulb is hung under its lantern.

### The road and the cars

The road is two lanes wide now (`road_width`, 6.6 m), climbs to a crown
down its middle and has a dashed line painted along it (`road_line` and
the numbers after it). The water still keeps to the near gutter: how far
out it can reach is `water_reach`, not the road's width.

A generated car is one model with one picture in which the body is
white. `scenery/car_paint.gdshader` paints the bodywork alone in the
car's colour, makes the hubcaps and bumpers bright metal, and leaves the
glass, tyres, trim and lamps as they are. It knows which is which from a
paint map, `car_body_paint.png`, made by `art/tripo/paint_mask.py` from
the model (where the wheels and bumpers are) and its picture (what is
pale there).

Cars also come up the far lane (`far_traffic`, `scenery/far_traffic.gd`).
They are only to look at and touch no water.

### Pouring water

Water out of a curb pipe or a hose is `effects/pour.gdshader`: a flat
tongue that arcs over, draws in to a rope as it speeds up, and tears into
strands. Its size and path come from the same flow and speed the water
simulation is given. The hydrant has its own jet, and a burst main wells
up as `effects/boil.gdshader`. A hose lies on the sidewalk however steep
the street is, and hangs over the curb. Inside the storm drain
the sheet off the lip is `sewer/falling_water.gdshader` and the pool is
`sewer/sewer_water.gdshader`. On the gutter's own surface, foam boils in
place where a stream lands and rides the current everywhere else.

### Roman paving

`paving_stones` lays a road of big uneven stones in place of the tar.
`street/paving_stones.gd` makes one table of stones (where each is, how
high it stands) and everything asks it: the water's bed, the ground a
boat hits and what is drawn. So shallow water runs down the joints,
breaks over proud stones and pools behind them. The numbers are under
"Roman paving": stone size, joint width and depth, how uneven, and the two
wheel ruts, which carry water of their own.

`obstacles/stepping_stones.gd` puts rows of raised blocks across the road
(`stepping_distances`, up to three rows). The water heaps up above a row
and races through the gaps.

### Curbs and banks

`curb_stone` names the photograph set the curb, gutter pan and walk are
made of: poured concrete everywhere by default, cut granite on Main
Street, the farm lane and the mountain road. `lawn_slope_near` and
`lawn_slope_far` say how steeply the ground climbs behind each curb. The
mountain road climbs at about one in two behind the curb the water runs
along and falls away past the guard rail. On a dry day (`storm_strength`
0) the road is dry: no dark wet film and no puddles.

### The far horizon

Past the last lawn there used to be nothing but haze. Now a picture of
far-off trees, roofs and poles stands in a ring round the whole street
and fades into the sky above it. See `art/backdrops/README.md` for where
the pictures came from and how to add one. The numbers are under Street
scenery: `backdrop`, `backdrop_distance`, `backdrop_height`,
`backdrop_tint`, `backdrop_fade_from` and `backdrop_fade_to`.

### The houses on their lawns

`scenery/house_row.gd` decides which houses stand along a street and
where, and both the scenery and the street read it. The street levels
its lawn from half a metre in front of the houses back, carries the
ground on behind them (`yard_depth`), and smooths the lawn's lumps where
paving crosses it. The scenery lays a concrete walk from the sidewalk to
each front door and a driveway up to each garage (`walk_width`,
`walk_color`), and stands each house on the level ground. In the alley
some of the bins have blown over (`bins_tipped`).

### Photographed surfaces

The road, the sidewalk, curb and gutter, the lawns, the culvert's
concrete, the brick of the catch basin and the rusted iron of the drain
are photographs of real surfaces: colour, a normal map for the fine
bumps and a roughness map so that the wet shine breaks up the way it
does on real tarmac and concrete. They are from Poly Haven and are CC0,
public domain. `art/textures/LICENCE.md` lists each one and what it is
on. `art/textures/textures.gd` hands them to the shaders.

A photograph laid over a street repeats, and from a child's height the
repeat shows. So each is sampled twice at different sizes and offsets
and the two are blended by a slow noise, which hides the tile. Only the
detail of the photograph is used, its colour divided by its own
average, so the game's own colours for each surface (which change with
the wet, the theme of the street and the time of day) are kept. The
pictures are stored lossy in the build and unpacked when first loaded,
which keeps the download 20 MB smaller at the cost of about 150 MB of
graphics memory (set `compress/mode=2` in their `.import` files for a
phone). They are filtered at sixteen times anisotropy, because nearly
everything is seen at a grazing angle.

Tree bark, house roofs and boards, and the alley fence carry
photographed detail too (`scenery/photo_surface.gd` says which picture
goes on which surface). It shows from three to ten metres; further off
the depth of field has it.

`art/blender/build_scene.py` builds the gutter in Blender at true size. It
rendered the three looks the diorama was chosen from:

    blender -b --python art/blender/build_scene.py -- diorama picture.png
    blender -b --python art/blender/build_scene.py -- lowpoly picture.png
    blender -b --python art/blender/build_scene.py -- story picture.png

### The props

`art/blender/build_props.py` builds every prop from nothing (no asset
files) and writes each to `art/models/props/<name>.glb`:

    blender -b --python art/blender/build_props.py -- art/models/props

Then open the project in Godot, or run `godot --headless --path . --import`,
to bring the new files in. Each prop is one mesh at real size, and its
surfaces are named for their materials. The game fetches them by name
through `Props` (`scenery/props.gd`) and repaints the named surfaces it
wants to vary: `paint` on a house, the car, a can, a cup or a ball,
`petal` on a flower, `glass_lit` for a window with a lamp on, `lens` on a
street lamp. To change a shape, edit its function in the script and run
it again. To swap in a model made by hand, save it over the `.glb` with
the same material names.

To build only some of them, name them after the folder:

    blender -b --python art/blender/build_props.py -- art/models/props tree_a hedge

The alley is made of `brick_wall` (four metres, every brick its own piece
and shade), `board_fence` (two metres of weathered boards) and
`wheelie_bin`. The park is `tree_a`, `tree_b`, `tree_c` (a leaning trunk
that forks, with a crown heaped on the limbs), `hedge` and `park_bench`.
The scenery lays walls, fences and hedges end to end along the back of the
sidewalk, following the street as it bends and falls.

The props are imported with Godot's automatic simplifying turned off
(`meshes/generate_lods=false` in each `.import` file), because it chewed
up the wheels and tyre treads. Keep that setting for any new prop.

### The street

The three pictures are in `art/looks/`. Add `--draft` for a quick small picture. `art/blender/gutter_street.blend` is
the diorama scene saved, to open and work on in Blender. The same script
exports models for the game:

    blender -b --python art/blender/build_scene.py -- diorama --export art/models

The paper boat in the game is `art/models/paper_boat.glb`. The other models
in that folder are ready but not placed yet.

## Layout

| Folder | What is in it |
| --- | --- |
| `tuning/` | The one tuning resource and its script |
| `street/` | The block: curb, gutter, road and the pothole's shape, built in code along a curve |
| `addons/regatta_water/` | Reusable GPU solver, wind, grid queries, mesh, shader, demo and tests |
| `water/` | Game integration for street geometry, weather, obstacles, floating bodies and debug arrows |
| `boat/` | Floating bodies and boat materials, the kinds of part, a boat's design, the boat built from one, and the record of what a run did to it |
| `bench/` | The build bench |
| `storm/` | The storm clock, the rain, the wind, the lightning, and the things that happen by chance |
| `finds/` | Parts caught in the gutter to find, and the pocket that remembers what has been won and found |
| `ui/` | The look of every page and panel: the style's colours, sizes and fonts, the pill button, the tile, the chunky shapes, the club's front page and the make-a-gutter page |
| `input/` | The pointer input layer: position, press, drag and release |
| `kid/` | The player: blowing, and rocks set down in the gutter |
| `obstacles/` | Everything in the table above, and what each does to the bed |
| `debris/` | Floating junk and the spawner that feeds it in |
| `scenery/` | Houses, flowers, streetlamps, the sky, clouds and weather, the frogs and the passing car |
| `effects/` | Spray: drops and mist |
| `art/` | The Blender scene script, the saved scene and the exported models |
| `camera/` | The camera that runs beside the boat |
| `game/` | The main scene, the thin game loop, the HUD, the rest panel and the end of run report |
| `tools/` | Command line checks |

## Checking from the command line

These need the Godot executable on your path as `godot`.

```
godot --headless --path . --import
godot --path . --resolution 320x180 --fixed-fps 120 -s tools/water_check.gd -- 0.5 20
godot --path . --resolution 320x180 --fixed-fps 60 -s tools/sim_check.gd -- 0.7 120
godot --path . --resolution 320x180 --fixed-fps 120 -s tools/physics_check.gd
```

The first imports the project and reports script errors. It can run with no
display. The others open a small window, because the water simulation
needs a graphics device and a display compatible with its driver. Use
`--disable-render-loop` for simulation timing. The checks return exit code
2 if the water cannot run. See the audit for the standalone tests.

The second runs the water alone with the storm held at 0.5 for 20 seconds
and prints a table, one line for each metre of gutter: depth, speed, how
wide the water has spread, and whether it is shooting or slow (Froude above
or below 1). Add `poke` to pull the leaf dam apart halfway through, or
`every 5` to print the table every 5 seconds.

The third runs one boat down the block with the storm held at 0.7 for up to
120 seconds of game time, and prints how the run ended. Put `cycle` in place
of holding the storm still to let it rise and fall by its curve. Add
`detail` after the numbers for a line every second, `poke` to clear the leaf
dam before the boat reaches it, or `hold` to
keep carrying the boat back upstream so you can time how long it takes to
soak and sink.

The fourth measures the forces on a boat against what they should be: how
hard the bed churns the water against the shear speed, how the wind falls
away toward the ground and behind the curb, what a boom of twigs held
across the channel does to the water, how fast a raft drifts beside the
water carrying it, and how hard the wind pushes a leaf sail at different
angles. Run it after changing any number under Water, Floating or Wind.

All of them run on the first gutter. Set `GUTTER` to a number from 1 to 23
or a course ID such as `woods` in the environment to run them, or the game, on another. Set `TITLE=0` to start
the game at the bench without the front page, and `HAPPENINGS=0` to keep
the street quiet. Some decorative and gameplay randomness remains.

To check the builder and sailing controls on the first gutter, run
`godot --windowed --resolution 960x540 --fixed-fps 60 -s tools/play_check.gd`.
This needs a rendering device. It exercises mouse input, saved joints,
notifications, rock placement and pickup, dam failures and leaf drift.

## The pages and panels

The front page, the bench, the HUD, the report and the make-a-gutter page
follow one style guide: a cream page, ink outlines, pastel blocks with one
chunky shape each, pill buttons that spring under the pointer, hard offset
shadows only on things that lift, no gradients, and a dark theme (the
Dark button on the front page). `ui/style.gd` holds its colours, sizes and
radii under the guide's own names, scaled from the guide's pixels to the
3840 by 2160 base. Headings are set in Fraunces and everything else in DM
Sans, both under the SIL Open Font Licence, with the licence texts beside
the font files in `art/ui/fonts/`. Words on the pages are short plain
sentences in sentence case.

A panel that draws itself redraws only when something it shows has
changed, not every frame.

The picture on each part's button at the bench is the part itself: the
same model the boat is built from, rendered once into a small picture
(`boat/part_icons.gd`), so a new part never needs an icon drawn for it
and the picture cannot disagree with the thing.

No two buttons or labels lie over one another on any page, and the
side sheets at the bench shrink their buttons rather than reach the
tray. Every page, the HUD and every sheet are checked at 16:9, 16:10,
4:3 and 21:9, with the longest words and biggest boats they can be
asked to show. A figure too long for its block on the report is set
smaller to fit, and a very long report rolls with the mouse wheel. The
make-a-gutter page gives each thing the room it needs, so a short gutter
holds fewer things, and says "It is full" when it is.

## Build order

- [x] 1. Flow field, drawn with debug arrows
- [x] 2. A test cube that floats and rides the current
- [x] 3. Water surface and shader
- [x] 4. Paper boat with sogginess
- [x] 5. Stick: poke and wave (since replaced by breath and rocks)
- [x] 6. Leaf dam, tire and driveway dip (the tire was later taken out for a fallen branch, fallen bricks and a garbage can on its side)
- [x] 7. Storm cycle with rain
- [x] 8. Storm drain, end of run and restart

After milestone one:

- [x] Stormy daylight: sun showers, clouds that darken with the storm, a rainbow, frogs
- [x] More hazards: gravel, cracks, pothole, whirlpool, hose and curb pipe
- [x] Floating junk: twigs, cans, cups and balls
- [x] Water and floating in real units at true scale
- [x] Art direction chosen: the diorama look, now in the game
- [x] Steering by breath and by rocks set down in the gutter (the stick is gone)
- [x] Real water: a shallow water simulation in place of the scripted current
- [x] World effects that come out of that water: backwater, dam break, waterfall, pooling, standing waves, a drain grate
- [x] Passing cars that throw a wave at the gutter
- [x] Deeper physics: boats push back on the water, the slope of the surface, drag that depends on which way a stick lies, churn from the bed
- [x] Wind as a field: weaker near the ground, sheltered by the curb, gust fronts and flurries; sails that work by their angle and height
- [x] Clouds and spray
- [x] Rocks as real dams
- [x] Wind gusts, a fire hydrant that lets go, a burst water main
- [x] Lifting a stranded boat back in, at a price
- [x] Things to tie with: fishing line, butcher's twine, yo-yo string, sticky tape, super glue
- [x] First pass at a realistic look: street, water, boat parts, leaves, lens
- [x] Blender models for what was still blocks: houses, flowers, grass, lamps, hydrant, tyre, car, frog, rocks, junk
- [ ] Sculpted or scanned models and painted textures, where the built-by-script ones fall short
- [ ] More world effects: a second car lane, things washed in off the road
- [x] Several gutters to work through, each with its own shape and trouble
- [x] Five gutters of different length, steepness and setting: street, alley, park, hill, the bottom road after dark
- [ ] Things only one gutter has (a culvert, a puddle the size of a pond, a road under repair)
- [x] Ship building from small found parts: twigs, matchsticks, lolly sticks, bottle caps, corks, a leaf sail
- [x] Damage, and the report at the end of a run: what broke, what held, what to replace
- [ ] More to build with: foil, a paper sail, things found along the gutter
- [ ] Bring the Blender props (leaves, can, hydrant, houses, trees) into the game
- [x] An origami book: five real folds taught step by step, pages torn out and caught down the gutters
- [x] Paper that soaks part by part, lists to its wet side, and comes unfolded
- [x] Lashings that let go for a reason: knots work loose, tape peels wet, glue snaps or loses what it holds
- [x] Sails, parasols, feathers and passengers moved, flipped, torn and tipped by the wind
- [x] Leaves and litter that flutter, skitter and fly in the same wind, and trees and grass that sway
- [x] The pothole as a real broken hole, one shape for the water, the ground and the picture
- [x] Generated models for the hydrant, rocks, bench, duck and passengers
- [ ] Pockets turned out once a day, swaps with other kids, more kinds of paper
