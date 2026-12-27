# Rainy Day Regatta Club · Water and wind audit

Reviewed 27 December 2026 against `b83f13a` and updated through `7f481e9`. The scope covers the path from
storm and wind generation through GPU transport, obstacles, sampling,
buoyancy, sail forces, reaction on the water and the rendered game. It also
covers independent use of the [MIT package](addons/regatta_water/README.md).
The save system, economy, asset rights and every possible player-built
craft were outside this physics and rendering review.

The later course update at `2e58f38` adjusted the woods and dry wash.
Both passed a four-second full-rain grid check after integration. The
frame times below predate that retuning. The standalone engine is now
available as [Rillwake v0.1.0](https://github.com/ZackieShan/Rillwake/releases/tag/v0.1.0).

## Water in the updated game

![Native 4K stream with submerged stones, swirling reflections and rain rings](docs/water-4k.jpg)

[Our street](docs/curb-4k.jpg) and [Maple Court](docs/valley-4k.jpg)
show the same shader over concrete. All three frames come from the running
game with the HUD hidden. The stream, valley gutter, folded grates and
pipe ending come from the newer main branch. The original grate and
pipe implementations are unchanged.

### 4K performance

Godot 4.8 stable, Linux, Wayland, Forward+ Vulkan, Radeon 8060S.
The benchmark launches a paper boat in steady rain and triggers a gust.
Each row covers 480 frames after 60 warm-up frames. Two 120 Hz physics
ticks run per frame. The game clock advances at a fixed rate, while the
benchmark measures elapsed wall time in a minimised window with VSync off.
These are throughput measurements. Display presentation, input latency
and sustained frame pacing during an entire race remain untested.

| Course and storm strength | Mode | Mean FPS | Mean ms | 95th percentile ms | 99th percentile ms | Frames within 16.67 ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Our street 0.61 | Initial audit `61ec5c2` | 31.3 | 31.98 | 34.43 | 35.33 | 0.0% |
| Our street 0.61 | Native | 67.1 | 14.90 | 16.51 | 17.35 | 95.8% |
| Our street 0.61 | Balanced | 89.3 | 11.20 | 12.46 | 13.56 | 100.0% |
| Storm of the year 1.00 | Native | 55.3 | 18.07 | 20.38 | 21.01 | 17.3% |
| Storm of the year 1.00 | Balanced | 70.1 | 14.27 | 16.21 | 17.00 | 98.1% |
| Stream in the woods 1.00 | Native | 40.5 | 24.67 | 27.21 | 27.89 | 0.0% |
| Stream in the woods 1.00 | Balanced | 73.3 | 13.64 | 15.50 | 16.25 | 99.6% |

The first row uses the same benchmark on the initial audit revision.
Native keeps the 3840 × 2160 scene and the water’s reflection pass. It uses
FXAA and skips general scene reflections, SSAO, glow and lens blur.
Balanced uses FSR to upscale from 2688 × 1512 on streets and 2304 × 1296
on streams. In streams it also uses a single 10 m directional shadow map
and a coarser mesh LOD threshold. The HUD retains the full output resolution.
Cinematic restores the extra effects and 2× MSAA. Press F4 on the street
to cycle modes. Every mode uses the same water grid and physics rate.

**Balanced averaged above 60 FPS in all three scenes.** The storm
and stream still had some frames over budget. Native missed that average
in both full-rain scenes. The woods initially averaged 47.3 FPS in
Balanced. The streambed now blends bank and pebble textures only at
their boundary. Small patches of vegetation can be culled independently
and undergrowth drops out around 12 m. The street shader also skips
texture work for materials that do not contribute to a pixel.

The solver combines overlapping hull patches in a forcing map
once per batch and queues readback with the compute pass. The game still
waits for current water data every tick. The wind field shares cross-stream
samples and precomputes shelter by row. Surface ripples follow the flow
in two overlapping phases. Local vorticity rotates the fine detail.
Reflections use depth refinement, roughness-dependent filtering and an
edge fade to the sky. Water absorbs red light faster than blue along the
refracted path.

### Dynamics and gameplay

- All 25 standalone checks passed, including 11 CPU checks. A separate
  project imported and ran the engine and interactive demo without game assets.
- In 4 cm of water the test pulse travelled at 0.6258 m/s against the
  shallow-water prediction of 0.6264 m/s. After 1.2 seconds the crest
  retained 62.8% of its initial height, versus 51.8% with the limiter
  correction disabled. The still-lake drift was 1.3 × 10⁻⁸. The closed
  dam-break test measured 5.6 × 10⁻⁸ relative volume error.
- Neighbouring currents exchange equal and opposite tangential momentum.
  A rotating test field recovered its expected curl. The subgrid eddy
  stencil passed a discrete divergence check before scaling by local flow.
  The four probes measured longitudinal spread of 1.16, 0.92, 1.12 and
  1.12 times RMS shear speed. One remains below the tuning target.
- The twig barrier raised depth from 28.3 to 34.7 mm and reduced current
  from 0.82 to 0.67 m/s. The raft drifted at 0.943 m/s beside water at
  0.990 m/s. Sail forces at 0°, 30°, 60° and 90° were 17.2, 15.3, 10.0
  and 1.7 mN. Wind shelter now accounts for both stream banks and for
  the small lip on a valley gutter.
- All 23 layouts completed four seconds at full rain with finite grid
  values, nonnegative depths and foam in range. The first course held
  1,914.1 L after 20 seconds with its dam opened at 10 seconds. Peak
  current above 2 mm depth was 1.80 m/s.
- During testing the car added a sheet of water regardless of tyre depth.
  A tracked boat hit the curb at 16.51 seconds and capsized. Tyres now
  transfer momentum to existing water with a depth-limited spray term.
  Closed-basin checks cover a wet surge and a dry bed.
- **Race balance remains open.** At storm 0.61 with the dam cleared,
  one run before merging the new courses finished in 49.1 seconds.
  After the merge the boat sank at 18.5 m after 28.0 seconds. At 0.70
  the merged game reached the drain in 55.3 seconds at 38.2 m, with 38%
  sogginess and a peak tilt of 39°. A pre-merge run grounded near 30 m.
  Single replays cannot establish a completion rate. Repeat controlled trials across hulls, traffic and weather before
  changing difficulty.

## Initial gameplay comparison at `61ec5c2`

The first street at about 0.8 s after launch, captured from the running
game. The baseline uses storm strength 0.65 and the updated clip uses 0.61.
These frames show reflection coverage, rain detail and surface texture.
The runs differ slightly in weather and position.

| Original | Updated |
| --- | --- |
| ![Original surface at the first curb](docs/water-before.jpg) | ![Local curb and can reflections and impact rings](docs/water-after.jpg) |

## Initial findings and changes

| Priority | Finding | Change and evidence |
| --- | --- | --- |
| High | The camera supplied one wind vector for the whole gutter. Its movement also changed the noise advection. | Wind now advects with the mean flow. A travelling front targets the boat and eases in and out. Water samples local wind in the street frame every 0.4 m by 0.125 m or finer, including shelter. Opposing stresses and query independence have regression checks. |
| High | Surface drag ignored the current. A generic hull also skipped air drag whenever the air was still. | The solver integrates quadratic air–water slip over each substep. Generic hulls now use relative wind in calm air. The sail readout resets each tick and totals active sails. |
| High | Drag slowed the current, but a motionless hull in still water displaced nothing. | Buoyancy supplies a pressure head distributed over each immersed patch. The same pressure enters both sides of shared faces. A sealed-basin test verifies depression and volume conservation. |
| High | A dry-cell shortcut erased residual water. No closed boundary existed to measure isolated volume error. | Thin films persist and drain. Closed walls support conservation tests. The timestep estimate uses both grid spacings, gravity, a design depth and the speed cap. |
| High | The original physics harness logged 241 freed-boat HUD errors in one run. Checks could succeed on frozen fallback water. | The harness calls game cleanup. All three game checks return code 2 without compute. Boat, dam and sail checks now detect invalid states or regressions. Fixed storms also fix weather type and settle initial water. |
| Medium | Surface forces used a tangent with a vertical component. Artificial slope forces and street grade could affect heave twice. | Horizontal axes now define slope and hull feedback. Vertical flow follows the measured surface gradient along the current. |
| Medium | Regular cross-hatching and bright sky dominated the water. The material lacked nearby scene reflections and bent foreground objects into the bed. | Depth-tested refraction, path-length absorption, Fresnel attenuation, local reflections, wind-driven capillary normals, hull foam and fading impact rings. The surface fades refraction at screen boundaries. Rain streaks taper near their ends and fade close to the lens. |
| Medium | Other games needed street, weather and tuning classes to reconstruct the full pipeline. | Reusable wind, GPU transport, sampling and drawing are isolated in one directory with a demo and test runner. A clean Godot project imported and ran the package without any game assets. |

## Initial results at `61ec5c2`

Godot 4.8 stable, Linux, Forward+ Vulkan, AMD Radeon 8060S. The game uses
120 Hz physics. Simulation timing below excludes drawing. The full-game
tests used a guest profile and disabled random street events.

| Experiment | Observed result |
| --- | --- |
| Standalone checks | 18 passed, including 9 CPU-only wind and query checks |
| Still water on irregular terrain with dry islands | Largest absolute channel change 0.000000011 over 400 steps |
| Closed dam release onto dry ground | Relative mass error 0.000000009 over 800 steps, with water reaching the downstream probe |
| 15-twig barrier, first street, storm 0.5 | Depth rose from 28.2 to 34.7 mm. Speed fell from 0.82 to 0.66 m/s. Disabling feedback restored 0.82 m/s. |
| Starter raft drifting for two seconds | Raft 0.925 m/s, nearby water 0.931 m/s |
| Leaf sail at 0°, 30°, 60°, 90° | 17.3, 15.7, 10.6, 1.7 mN in 3 m/s wind. The face-on flat-plate estimate was 18.1 mN. |
| All 17 street layouts | Four-second full-intensity runs checked the final grid on each layout for finite values, nonnegative depth and bounded foam. This is a smoke test, not a complete playthrough of each course. |
| First street at full intensity | Dam opened at 10 s. At 20 s the grid held 2,242.9 L and the fastest current above 2 mm depth was 1.85 m/s. |
| Paper boat, storm 0.7, dam cleared | Reached the storm drain at 38.1 m in 45.7 s, 34% soggy. Top speed 1.73 m/s, maximum tilt 74°. |
| Physics cost | Baseline 1.1 ms/tick. Updated runs averaged 1.6–2.4 ms/tick over 3,017 ticks each. The available budget at 120 Hz is 8.33 ms/tick. The baseline included the HUD errors. |
| 4K rendering | Godot Movie Maker reported 23.87 ms of GPU time per frame across 238 frames at 3840 × 2160. Capture uses fixed simulation time. A 60 FPS target allows 16.67 ms, so the measured scene exceeds it. |

An earlier test at the same nominal storm strength reached the drain after
91.1 s. Another sank after 28.5 s. Inspecting the harness showed that a
fixed intensity still allowed random weather type and initial water from
the previous weather. The final fixed scenario sets both. These single
runs do not establish a completion rate or bitwise replay determinism.

## Remaining work by priority

1. **Frame time and device coverage.** The first street transfers 1,294,080
   bytes per readback, about 155 MB/s at 120 Hz, plus display uploads. The
   solver synchronises each tick. Profile GPU stalls, compare reflections on
   and off, then test a GPU-resident surface with small asynchronous hull
   probes. Measure the latency before changing gameplay. Mobile, Windows,
   other GPUs and the export build remain unverified.
2. **Calibration and stability.** The limited solver still damps short waves.
   The step estimate assumes depth up to 0.25 m at the game's default speed
   cap. Large custom floods may exceed that bound. Instrument peak depth
   and the local Courant number before using deeper domains. Compare arrival
   time, wave attenuation and raft forces with measured flume data and repeat
   at half cell spacing. Check the turbulence scale against measurements in shallow channels.
3. **Hull and air fidelity.** Pressure and drag are finite patches with a
   48-point budget. Feedback is delayed by the game tick and does not
   guarantee exact momentum exchange. Wind includes wall shelter, height
   and culvert cover. Buildings, moving-car wakes and sail shadowing remain
   unresolved. Player breath acts on objects but does not drive a separate
   resolved jet on the water.
4. **Visual realism.** Reflections lose offscreen and transparent objects.
   Ripples and spray are visual details. The one-layer solver cannot overturn
   waves, entrain air or resolve an underwater vortex. Inspect temporal
   shimmer, contact shadows and the transition between the wet road and
   gutter. The overall scene still has stylised props and lighting. The
   current build falls short of photographic realism.

## Reproduce

Use a Vulkan-capable display and Godot 4.8. The first two commands also
work without a display. Run the commands from the project root.

```bash
godot --headless --import
godot --headless -s addons/regatta_water/check.gd -- wind-only
export TITLE=0 HAPPENINGS=0
check_regatta() {
    godot --windowed --resolution 320x180 --disable-render-loop --fixed-fps 120 -s "$@"
}
check_regatta addons/regatta_water/check.gd
check_regatta tools/physics_check.gd
check_regatta tools/water_check.gd -- 1.0 20 poke
check_regatta tools/sim_check.gd -- 0.61 120 poke
check_regatta tools/sim_check.gd -- 0.7 120 poke
for street in {1..23}; do
    GUTTER="$street" check_regatta tools/water_check.gd -- 1.0 4 || break
done
for course in home storm woods; do
    rain=1.0
    if [[ "$course" == home ]]; then rain=0.61; fi
    for mode in native balanced; do
        GUTTER="$course" REGATTA_RENDER="$mode" godot --windowed --minimized \
            --resolution 3840x2160 --disable-vsync --fixed-fps 60 \
            -s tools/render_check.gd -- 480 "$rain"
    done
done
```

The standalone suite reports a failure count. Also inspect game logs for
script or shader errors, which Godot can emit without a nonzero exit code.
