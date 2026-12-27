# Rillwake

A Godot 4.8 library for metre-scale, shallow free-surface flows. It includes
a GPU solver, a wind field, a tiled mesh and material, and CPU queries for
gameplay. The [MIT license](LICENSE) covers this directory only.

## Try the basin

Copy this directory to `res://addons/regatta_water` in a Forward+ project.
Import the project, open `demo.tscn` and run the scene. Click the water to
send a wave across the tiled floor. The demo creates its own camera, lights,
basin and initial dam break. There is no editor plugin to activate.

```sh
godot --headless --import
godot res://addons/regatta_water/demo.tscn
godot --disable-render-loop -s addons/regatta_water/check.gd
godot --headless -s addons/regatta_water/check.gd -- wind-only
```

The full check requires a display and RenderingDevice with RGBA32F storage
and linear filtering. Exit codes are 0 for success, 1 for failed checks and
2 for unavailable compute. The headless subset checks wind and grid queries.
The demo and tests were run with Godot 4.8 stable, Forward+ and Vulkan on Linux.

## Integrate a simulation

1. Create a `ShallowWater` and call `start(width, height, shader)` with
   `preload("res://addons/regatta_water/shallow_water.glsl")`. Handle a false
   result before stepping. Both dimensions must be at least two.
2. Supply `set_maps(bed, aux)` and `set_water(state)`. Each argument is a
   PackedFloat32Array with four floats per cell, indexed from
   `4 * (row * width + column)`. Supply finite values in SI units.
3. Each physics tick, choose bounds covering depth and speed including
   disturbances. Use `substeps` to divide the tick. The values are bounds
   supplied by the caller. They are not measured automatically.
4. Read the returned bytes once and reuse the resulting float array for all
   queries that tick. Free GPU resources with `stop()` on exit.

| Map | R | G | B | A |
| --- | --- | --- | --- | --- |
| Bed | Elevation | Manning n | Base feed in m/s | Additional feed at full storm |
| Aux | Feed speed along | Feed speed across | Drain rate in 1/s | Reserved |
| State | Depth h | h times along speed | h times across speed | Foam fraction |
| Optional air | Along wind at 10 m | Across wind at 10 m | Rain exposure from 0 to 1 | Reserved |

Depth, feeds, roughness and drainage must be nonnegative. The default
domain is a closed tank with reflecting walls. For a channel, set
`params[ShallowWater.OPTIONS] = 0.0` and supply positive inlet roughness.
Column zero becomes a prescribed inlet and the opposite end permits outflow.

```gdscript
# Example inside _physics_process(delta), after initialisation.
var cell := Vector2(0.04, 0.025)
var steps := ShallowWater.substeps(cell, delta, 0.25, 8.0)
var params := ShallowWater.parameters(cell, delta / steps)
params[ShallowWater.WIND] = 4.0
var data := solver.step(params, steps).to_float32_array()
var sample := RegattaSample.new()
sample.read(data, bed, Vector2i(solver.columns, solver.rows), cell, Vector2(1.2, 0.3))
print(sample.depth, sample.current, sample.gradient, sample.vorticity, sample.foam)
```

Query coordinates are metres from the grid corner. Positions outside the
grid clamp to its edges. The wet threshold defaults to 0.8 mm for gameplay.
The solver retains thinner films. A sample blends surface heights and
velocities over wet neighbours. Slope and vertical vorticity (in 1/s)
require four wet cells and return zero near dry banks. For floating objects,
`RegattaSample.eddy(noise, pos)` returns a dimensionless velocity fluctuation.
Pass smooth simplex noise at frequency 1 with two octaves. Use position
`(downstream / length, across * 1.6 / length, time / lifetime)` in a moving
frame. Multiply the result by a local turbulent velocity scale.

### Forcing and coupling

`parameters` fills a uniform block. Use the offsets defined in
`shallow_water.gd`. Lengths and velocities use grid axes, positive along
columns and rows. The optional arrays have four floats per entry.

| Index or offset | Meaning |
| --- | --- |
| 0–2 | Substep seconds and cell widths |
| 3–6 | Storm fraction, inlet depth, inlet reference elevation and inlet slope |
| 7–9 | Gravity, numerical dry threshold and speed limit |
| 10–11 | Brush count up to 12 and cross-stream origin |
| BRUSH_PLACE, BRUSH_PUSH, BRUSH_MORE | Centre and two positive radii, then depth feed, two feed velocities and relaxation rate, then outward speed in the first component |
| WIND | Uniform along and across wind at 10 m, paddle count up to 48, drag coefficient times air/water density ratio |
| PADDLE_BOX | Lower and upper corners enclosing every paddle footprint |
| PADDLE_PLACE, PADDLE_PUSH | Centre and two positive radii, then body velocities, drag in m/s and peak pressure head in metres |
| OPTIONS | Closed ends flag, spatial wind flag, wave correction (0.82), shear mixing (0.045) |

The finite-volume solver uses hydrostatic reconstruction and HLL fluxes.
A minmod limiter restores part of the wave height lost to numerical
diffusion on smooth wet stencils. It fades out at steep fronts. The shear
term exchanges tangential momentum between neighbouring streams. Set
`OPTIONS + 2` or `OPTIONS + 3` to zero to disable either term independently.
Keep the defaults when starting out. The wave check compares a moving
pulse against the same simulation with the correction disabled.

For a hull, spread the upward reaction over an elliptical patch of radii
a and b. The solver weights the pressure by the square of one minus
normalised radius squared inside the ellipse. Peak head equals lift divided
by `rho * g * PI * a * b / 3`. Use radii of at least 1.5 cells. Pressure
enters hydrostatic reconstruction on both sides of every face. It moves
water without a mass source. Each batch builds one forcing map. Overlapping
hull patches relax the current toward their drag-weighted mean velocity.

`RegattaWind` takes world-space horizontal velocities. Set `steady`, optionally
call `gust(target, velocity, seconds)`, and call `advance(delta)` once per tick.
`overhead(position)` returns wind at 2 m. Multiply by `height_factor(10, z0)`
for the solver. Apply `shelter_factor` to the wall-normal component as needed.
For spatial forcing, pass the air grid size as the fourth argument to
`start`, call `set_air` and set `params[ShallowWater.OPTIONS + 1] = 1.0`.
The air grid covers the whole domain at its own resolution.

### Drawing and limits

See [demo.gd](demo.gd) for texture creation. Use RGBAF images without
mipmaps. `RegattaSurface.build` defaults to +X along and −Z across. For a
bend, supply an origin and a horizontal unit cross-stream vector per column.
Set `air_map` and `has_air` for a spatial field or use `uniform_air`.
Update `water_map` and `flow_time` as the simulation advances. Turn off
`local_reflections` to reduce GPU cost.

The solver is depth averaged and explicitly stepped. It does
not resolve overturning, vertical circulation or individual droplets.
The renderer adds optical wave detail. Screen-space reflections only see
opaque geometry present in the depth buffer. Curved grids bend the mesh
and rotate vectors without solving curved-coordinate fluxes. The solver queues the
readback with the compute work, then synchronises each batch to deliver the
full current state to gameplay. Profile that cost
on target hardware before increasing grid size.
