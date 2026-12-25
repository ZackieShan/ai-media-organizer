# Gutter Boat

A kid sails homemade boats down a rain gutter. This is the milestone one
prototype: one block, one storm, one paper boat, a lungful of air and a pocket of rocks. The only question it
answers is whether the water feels good.

## How to run

1. Install Godot 4.8 or newer (standard build, not .NET).
2. Open Godot, choose Import, and pick `project.godot` in this folder.
3. Press F5.

## Controls

You never steer the boat. You are a kid crouched beside the gutter, and there
are only two ways to change where the boat goes: blow on it, or change the
water's path by putting things in it.

| Input | What it does |
| --- | --- |
| Press and drag | Blow. The breath starts where you pressed and blows toward where you drag, for as long as you hold and have air. It keeps pace with you as you run beside the boat |
| Click on the gutter | Set a rock down. The water parts around it, runs faster down its flanks and leaves a slack wake |
| Click on a rock | Pick it back up |
| Click on the leaf dam | Pull it apart so the water and the boat can get through |
| R | Gather all your rocks |
| Space | Launch a fresh boat at the top of the block. Rocks stay where you put them |

A lungful lasts three seconds and takes two to get back. You have five rocks.
You can only reach about a metre and a half from where you are.

| Key | What it does |
| --- | --- |
| F11 | Toggle fullscreen |
| F11 | Toggle fullscreen |

Debug keys, for feeling out the water:

| Key | What it does |
| --- | --- |
| Up / Down | Step the storm up or down and hold it there |
| T | Hold the storm clock, or set it running again |
| F1 | Show or hide the flow arrows |

## A run

It is a stormy day, seen from a child's height. The storm lasts three
minutes. It starts as a sun shower, with warm light, glints on the water and
a rainbow down the street. It builds to a downpour under swollen grey clouds,
with lightning at its height, and eases off until the sun is back.
Launch a boat and follow it down the block. A run ends when the boat sinks,
strands or goes down the storm drain at the end of the block. Space launches
the next boat and heaps the leaf dam back up. Once the rain has stopped,
Space starts a new day.

## The block

From the top of the block to the storm drain:

| Where | What | What it does |
| --- | --- | --- |
| 5.5 m | Gravel bar | White, fast water. In thin water the stones stand clear and a boat grounds on them until a wave lifts it over |
| 9 m | Crack | A heaved lip that trips a low boat, and a leak: the gutter runs thinner below every crack |
| 12 m | Leaf dam | Pools the water and blocks everything, junk included, until you pull it apart |
| 15 m | Garden hose | A steady stream whatever the weather. Deeper, faster water from there down, and a shove out from the curb |
| 18 m | Pothole | A hole in the gutter bed: slack, turning water with a boil at its far rim, and the last puddle when the gutter runs dry |
| 21 m | Parked car tire | Pinches the water into a fast chute against the curb |
| 23.6 m | Curb pipe | Roof water. Gushes in a downpour and drips in a drizzle, and throws boats out from the curb |
| 26.5 m | Crack | As above |
| 30 m | Driveway dip | A short drop with white water at its foot |
| 33.5 m | Whirlpool | Over a broken grate. Most of the current goes down the hole and the rest turns, so slow boats and junk are held and spun |
| 38 m | Storm drain | The end of the run |

Junk rides the same water: twigs, drink cans, paper cups and lost rubber
balls. A few pieces are lying about at the start, and the storm brings more,
from the top of the block and sliding in off the road ahead of the boat. It
bumps the boat, jams against the leaf dam and the tire, circles in the
whirlpool and goes down the drain.

The storm changes which of these matter. In a downpour the water is deep and
fast: the boat clears the gravel and the cracks without noticing, and the
trouble is speed, chop that soaks the paper, the chute, the drop and the
junk. As the rain dies the gutter thins to a trickle: the gravel, the crack
lips and stranded junk become walls, the cracks drink what little water is
left, and the hose is what keeps the lower block afloat.

## Tuning

Every tuning number lives in `tuning/tuning.tres`. Open it in the Godot
inspector, change a value, and press F5 again. Each value has a tooltip.
Boats and junk are all materials in that same file (weight, buoyancy,
stability, soak rate), so a new hull material is a new entry there.
Lightning is two soft flashes; set its brightness to 0 to turn it off.

## Water and scale

Everything is in real units, at real sizes, so numbers can be checked against
a tape measure and a kitchen scale.

- **The street.** A 15 cm curb, a 60 cm gutter pan and a block about 40 m long.
- **The water.** From 5 mm deep in a drizzle to 8.5 cm in a downpour. Its speed
  is not set by hand: it comes from Manning's formula, from the depth of the
  water at each spot and the slope of the street there (`manning_roughness`
  0.016 is broom-finished concrete). That gives about 0.25 m/s in a drizzle
  and 1.8 m/s in a downpour on this block. Steeper stretches run faster.
- **Floating.** Each hull is lifted by the weight of the water it pushes
  aside, so how deep it rides comes from its weight and size alone. The paper
  boat is 15 cm long, weighs 5 g and draws 2 to 5 mm. A drink can weighs 30 g
  and rides high; a twig rides low.
- **Drag.** The pull of the current on a hull grows with the square of how
  fast the water slips past it (`water_drag`).
- **Breath.** A breath is a jet of air at about 4 m/s that widens and fades
  over 80 cm. It pushes on the side a hull shows above the water, the same
  way drag does, so a paper boat with its peak up catches far more of it
  than a twig lying low.
- **Sinking.** Wet paper gets heavier and lets water in. The boat goes down
  when it weighs more than the water it can still push aside.

The readout at the top left shows the water's depth and speed and how many
millimetres the boat draws.

## Art

The look is the diorama: soft rounded shapes, wet glossy surfaces and shallow
focus, so the street reads as a tiny model seen from a child's height. In
the game that is smooth shading, a rounded curb, glassy see-through water
that turns to a mirror at a low angle, wet reflections and focus blur. The
blur and the wet reflections need the Forward+ renderer; on Compatibility the
picture is the same without them. Setting `water_glassy` to 0 in the tuning
file brings back the chunky flat-shaded water.

`art/blender/build_scene.py` builds the gutter in Blender at true size. It
rendered the three looks the diorama was chosen from:

    blender -b --python art/blender/build_scene.py -- diorama picture.png
    blender -b --python art/blender/build_scene.py -- lowpoly picture.png
    blender -b --python art/blender/build_scene.py -- story picture.png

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
| `street/` | The block: curb, gutter, road and pothole, built in code along a curve |
| `water/` | The flow field, the water surface and shader, and the debug arrows |
| `boat/` | Floating bodies and boat materials |
| `storm/` | The storm clock, the rain and the lightning |
| `input/` | The pointer input layer: position, press, drag and release |
| `kid/` | The player: blowing, and rocks set down in the gutter |
| `obstacles/` | Everything in the table above, and how each bends the flow |
| `debris/` | Floating junk and the spawner that feeds it in |
| `scenery/` | Houses, flowers, streetlamps, the sky and weather, and the frogs |
| `art/` | The Blender scene script, the saved scene and the exported models |
| `camera/` | The camera that runs beside the boat |
| `game/` | The main scene and the thin game loop |
| `tools/` | Command line checks |

## Checking from the command line

These need the Godot executable on your path as `godot`.

```
godot --headless --path . --import
godot --headless --fixed-fps 60 --path . -s tools/sim_check.gd -- 0.7 120
```

The first imports the project and reports script errors. The second runs one
boat down the block with no window, with the storm held at 0.7 for up to 120
seconds of game time, and prints how the run ended. Put `cycle` in place of
holding the storm still to let it rise and fall by its curve. Add `detail` after the
numbers for a line every second, `poke` to clear the leaf dam as the boat
reaches it (without it the dam stays shut), or `hold` to keep carrying the
boat back upstream so you can time how long it takes to soak and sink.

## Build order

- [x] 1. Flow field, drawn with debug arrows
- [x] 2. A test cube that floats and rides the current
- [x] 3. Water surface and shader
- [x] 4. Paper boat with sogginess
- [x] 5. Stick: poke and wave (since replaced by breath and rocks)
- [x] 6. Leaf dam, tire and driveway dip
- [x] 7. Storm cycle with rain
- [x] 8. Storm drain, end of run and restart

After milestone one:

- [x] Stormy daylight: sun showers, clouds that darken with the storm, a rainbow, frogs
- [x] More hazards: gravel, cracks, pothole, whirlpool, hose and curb pipe
- [x] Floating junk: twigs, cans, cups and balls
- [x] Water and floating in real units at true scale
- [x] Art direction chosen: the diorama look, now in the game
- [x] Steering by breath and by rocks set down in the gutter (the stick is gone)
- [ ] Bring the Blender props (leaves, can, hydrant, houses, trees) into the game
- [ ] Ship building
