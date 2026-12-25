# Gutter Boat

A kid sails homemade boats down a rain gutter. This is the milestone one
prototype: one block, one storm, one paper boat and a stick. The only question it
answers is whether the water feels good.

## How to run

1. Install Godot 4.8 or newer (standard build, not .NET).
2. Open Godot, choose Import, and pick `project.godot` in this folder.
3. Press F5.

## Controls

You never steer the boat. The mouse moves a stick.

| Input | What it does |
| --- | --- |
| Click on the water | Poke: a ring spreads out and pushes the boat away from that spot |
| Drag across the water | Sends small waves in the direction of the drag |
| Click on the leaf dam | Pokes it clear so the water and the boat can get through |
| Space | Launch a fresh boat at the top of the block |
| F11 | Toggle fullscreen |

Debug keys, for feeling out the water:

| Key | What it does |
| --- | --- |
| Up / Down | Step the storm up or down and hold it there |
| T | Hold the storm clock, or set it running again |
| F1 | Show or hide the flow arrows |

## A run

It is night and it is raining. The storm lasts three minutes: it builds to a
downpour, with lightning at its height, and eases off until the rain stops.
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
| 12 m | Leaf dam | Pools the water and blocks everything, junk included, until it is poked clear |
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
Boats and junk are all materials in that same file (buoyancy, weight,
stability, soak rate), so a new hull material is a new entry there.
Lightning is two soft flashes; set its brightness to 0 to turn it off.

## Layout

| Folder | What is in it |
| --- | --- |
| `tuning/` | The one tuning resource and its script |
| `street/` | The block: curb, gutter, road and pothole, built in code along a curve |
| `water/` | The flow field, the water surface and shader, and the debug arrows |
| `boat/` | Floating bodies and boat materials |
| `storm/` | The storm clock, the rain and the lightning |
| `input/` | The pointer input layer: position, press, drag and release |
| `stick/` | The stick: poke and wave |
| `obstacles/` | Everything in the table above, and how each bends the flow |
| `debris/` | Floating junk and the spawner that feeds it in |
| `scenery/` | Streetlamps and the dark houses |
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
- [x] 5. Stick: poke and wave
- [x] 6. Leaf dam, tire and driveway dip
- [x] 7. Storm cycle with rain
- [x] 8. Storm drain, end of run and restart

After milestone one:

- [x] Night look: dark street, streetlamps, lit windows, lightning
- [x] More hazards: gravel, cracks, pothole, whirlpool, hose and curb pipe
- [x] Floating junk: twigs, cans, cups and balls
- [ ] Ship building
