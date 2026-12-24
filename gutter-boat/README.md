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

The storm lasts three minutes: it builds to a downpour and eases off until
the rain stops. Launch a boat and follow it down the block, past the leaf
dam, the tire and the driveway drop. A run ends when the boat sinks, strands
or goes down the storm drain at the end of the block. Space launches the next
boat and heaps the leaf dam back up. Once the rain has stopped, Space starts
a new day.

## Tuning

Every tuning number lives in `tuning/tuning.tres`. Open it in the Godot
inspector, change a value, and press F5 again. Each value has a tooltip.

## Layout

| Folder | What is in it |
| --- | --- |
| `tuning/` | The one tuning resource and its script |
| `street/` | The block: curb, gutter and road, built in code along a curve |
| `water/` | The flow field, the water surface and shader, and the debug arrows |
| `boat/` | Floating bodies and boat materials |
| `storm/` | The storm clock and the rain |
| `input/` | The pointer input layer: position, press, drag and release |
| `stick/` | The stick: poke and wave |
| `obstacles/` | The leaf dam, the tire, the driveway dip and the storm drain, and how each bends the flow |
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
