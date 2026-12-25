# The Mall World

A small first-person liminal-space game. You don't remember falling asleep. You're
standing outside a clothing store in a shopping mall from the 80s. It's familiar,
but you've never been here before — at least not when you were awake.

The setting comes from the "Mall World" shared-dream folklore: the fountain, the
food court, signs you can't read, the family that freezes when you get close, the
wave behind the mall that never arrives, the door with daylight around its edges,
the trolley on the beach.

## Play

The game is plain static files, but browsers won't load modules from `file://`,
so serve the folder:

    cd mall-world
    python3 -m http.server 8000
    # open http://localhost:8000

| | |
|---|---|
| walk | `W A S D` or arrow keys (left thumb on a phone) |
| look | mouse — click the view to capture it, or drag (right thumb on a phone) |
| hurry | `Shift` |

Find the five test cards (circle, cross, waves, square, star). After the first
one, the mannequins start to move — but only while you aren't looking at them.
With all five, the staff door at the far end of the mall will open.

## How it's made

**Blender builds the mall.** `blender/build_mall.py` is a headless Blender script
that generates everything procedurally (rooms, shops, fountain, food court,
arcade, cinema, mannequins, the beach, the wave, the trolley), paints the tiling
textures, bakes the lighting with Cycles, denoises the bake with OpenImageDenoise,
and exports:

| file | what |
|---|---|
| `assets/mall.glb` | geometry, materials, albedo textures (two UV sets) |
| `assets/lightmap.webp` | baked diffuse lighting, 4096², for the second UV set |
| `assets/lightmap_2k.webp` | half-size copy used on phones |
| `assets/world.json` | colliders, spawn, card / mannequin / sign positions, trigger zones |
| `blender/mall.blend` | the generated scene, to open and edit in Blender |

Large surfaces get a lightmap; small props (clothes racks, chairs, plants) get
the same lighting baked into vertex colours. Nothing in the mall is lit at run
time, which is why it runs on a phone.

Rebuild (Blender 4.2+ / 5.x; either a normal install or `pip install bpy`):

    blender -b -P blender/build_mall.py -- --res 4096 --samples 64
    # or
    python3 blender/build_mall.py --res 4096 --samples 64

`--res 1024 --samples 8` gives a rough bake in a few seconds for layout work;
`--no-bake` skips lighting entirely.

**three.js runs the dream.** `game.js` loads the Blender export and adds what
moves: the player, the cards, the mannequins, the shoppers on their loops, signs
whose letters turn into shapes when you try to read them, a cinema screen showing
your own point of view, the door, the trolley. `audio.js` synthesises all sound
with WebAudio (no audio files): air-handling hum, a PA playing something you
almost recognise, the sea, and one tone in the left ear with a slightly different
tone in the right.

three.js (MIT) is vendored under `vendor/three/`.

Add `?debug` to the URL for a `mall` object in the console (`mall.go(x, z, yaw)`,
`mall.give(5)`).
