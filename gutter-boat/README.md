# Gutter Boat

A kid sails homemade boats down a rain gutter. This is the milestone one
prototype: one block, one storm, one boat and a stick. The only question it
answers is whether the water feels good.

## How to run

1. Install Godot 4.8 or newer (standard build, not .NET).
2. Open Godot, choose Import, and pick `project.godot` in this folder.
3. Press F5.

## Keys

| Key | What it does |
| --- | --- |
| Up / Down | Raise or lower the storm (debug) |
| F1 | Show or hide the flow arrows |
| F11 | Toggle fullscreen |

## Tuning

Every tuning number lives in `tuning/tuning.tres`. Open it in the Godot
inspector, change a value, and press F5 again. Each value has a tooltip.

## Layout

| Folder | What is in it |
| --- | --- |
| `tuning/` | The one tuning resource and its script |
| `street/` | The block: curb, gutter and road, built in code along a curve |
| `water/` | The flow field and its debug arrows |
| `boat/` | Floating bodies and boat materials |
| `storm/` | The storm value |
| `camera/` | The camera that runs beside the boat |
| `game/` | The main scene and the thin game loop |
| `tools/` | Command line checks |

## Build order

- [x] 1. Flow field, drawn with debug arrows
- [ ] 2. A test cube that floats and rides the current
- [ ] 3. Water surface and shader
- [ ] 4. Paper boat with sogginess
- [ ] 5. Stick: poke and wave
- [ ] 6. Leaf dam, tire and driveway dip
- [ ] 7. Storm cycle with rain
- [ ] 8. Storm drain, end of run and restart
