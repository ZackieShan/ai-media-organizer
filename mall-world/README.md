# The Mall World

A first-person liminal-space walk through a dream. You don't remember falling
asleep. You are standing outside a clothing store in a shopping mall from the
1980s. It is familiar, and you have never been here when you were awake.

The game follows the "Mall World" shared dream in the order people tell it:

1. **The mall.** The fountain, the food court, a bookstore, a candle store that
   smells of cinnamon. Signs look like English until you try to read them. Some
   shops are stocked with their gates down and the lights on. People shop, eat
   and walk past as if you were not there, in loops.
2. **The family** at a food-court table stops moving when you come near. Closer,
   something is wrong with their skin.
3. **The glass lift.** You press a button. It goes down about fifty floors, then
   sideways.
4. **The concourse.** A hundred storefronts; you cannot see the end of it.
5. **The escalator** takes far too long and gets steeper. You do not look down.
6. **Upstairs:** a wall of windows with an ocean behind the mall and no door to
   it, and a wave as tall as a skyscraper that does not move. A cinema showing
   one film: everything you have seen, through your own eyes. A department store
   where the shoppers never see you and the staff do.
7. **Out the back:** a break room where everyone stands up; a staff hallway and a
   voice through the wall; a bathroom that is a maze of stalls with no doors. A
   few stalls have doors. One opens.
8. **A hospital hallway** that widens into **an airport**. You have a flight to
   catch and cannot find the gate.
9. **A door with daylight round its edges:** the beach, an amusement park running
   with nobody at the controls, a hotel with a party on the top floor.
10. **The trolley.** Everyone on board applauds. It takes you round the building
    to a door you have not tried.

The people have no faces. Captions are short and in the game's own words.

## Play

The game is static files, but browsers won't load modules from `file://`, so
serve the game's folder (the one with `index.html` in it):

    python3 -m http.server 8000
    # open http://localhost:8000

| | |
|---|---|
| walk | `W A S D` or arrow keys (left thumb on a phone) |
| look | mouse: click the view to capture it, or drag (right thumb on a phone) |
| use | `E`, or click / tap the prompt |
| hurry | `Shift` |
| pause | `Esc` |

Options, added to the address: `?low` (lighter rendering: no mirror, no ambient
occlusion, smaller shadow map), `?high` (full rendering on a phone, and the
full-size lightmaps on any machine), `?2k` (half-size lightmaps), `?scale=0.75`
(render at a fraction of the window),
`?stage=<mall|ride|hall|upper|bath|hosp|beach|school>` (start somewhere else).

## How it is made

**Blender builds the world.** `blender/build_mall.py` runs headless and makes
every room from code, paints the tiling textures (albedo, roughness and normal
maps), bakes the lighting with Cycles, denoises it with OpenImageDenoise, renders
a reflection probe for each room, and exports:

| file | what |
|---|---|
| `assets/mall.glb` | all geometry and materials, one node per zone and part |
| `assets/lightmap_A…E.webp` | baked light for the five lightmap atlases (plus half-size copies) |
| `assets/probes.webp` | one panorama per room, for reflections |
| `assets/world.json` | zones, colliders, signs, where the people are, the paths things move on |

    pip install bpy pillow numpy
    cd blender
    python3 build_mall.py --res 4096 --samples 32 --prop-samples 96
    #   --only mall,lift,hall,esc,upper,bath,hosp,shore,school    build some clusters only
    #   --no-bake                                                  geometry only, in seconds
    #   --fio /path/to/Fio                                         where the prop library is

**The people** come from `blender/people.py`: six bodies made from the MakeHuman
base mesh, dressed and given hair by the script, faces smoothed away, with a
21-bone skeleton and eight animation clips each (idle, walk, browse, sit, eat,
stand up, applaud, drive).

    git clone https://github.com/makehumancommunity/makehuman
    python3 blender/people.py --mh /path/to/makehuman

**three.js draws it** (`engine.js`), as a physically based renderer with the
light baked in:

| | |
|---|---|
| Procedural noise | Any surface that left Blender as one flat colour is broken up by 3-D noise in the shader, and tiled textures get a slow large-scale drift so they do not repeat. |
| Normal mapping | Textured surfaces carry normal maps made from their height; flat-coloured ones get relief from the same noise as their grain (weave on cloth, pores on skin, pitting on rust). |
| Roughness maps | Textured surfaces carry roughness maps; the grain also shifts roughness, so chrome smears and rust goes dull. Wet sand at the waterline turns glossy. |
| Ambient occlusion | The baked light already darkens corners; a screen-space pass adds contact shading where things meet (and under the people, who are not in the bake). |
| Soft sun shadows | On the beach the sun is live: a 2048² shadow map with a blocker search, so shadows are sharp where they touch and soft far from what casts them. |
| Light through thin things | Flags, parasols, leaves, paper and skin pass some of the light that falls on their far side. |
| Planar reflection | The sea and the fountain are mirrors: the scene is drawn a second time from under the water and shown by Fresnel. |
| Water caustics | The sand under the shallows and the fountain's basin are lit by a caustic pattern computed from the curvature of a rippled surface. |
| Fresnel rim light | People and loose objects pick up the room's light along their edges. |
| Emissive bloom | Lamps, signs, screens and windows are brighter than white and bloom. |
| ACES tone mapping | The frame is kept in linear HDR and tone-mapped with the ACES filmic curve (Hill's fit), then graded, grained and vignetted. |

Other parts: box-projected reflections per room, portals (the stall door really
does open on the hospital), endless spaces drawn as instanced cells (the
concourse, the bathroom), signs whose letters turn into shapes as you look.

`stages.js` is the dream itself: one stage per place, in order. `people.js`
moves the people. `audio.js` mixes the room tone, footsteps and voices.

## Credits

- **MakeHuman** base mesh (makehumancommunity.org), CC0.
- **Fio** by Rufus Pearce (https://github.com/ViciousSquid/Fio), MIT licence:
  period props (chairs, clocks, signs, plants and the like), a curtain texture
  and the ambient sound samples in `assets/audio/` are taken from its asset
  packs and converted. The licence is in `licenses/Fio-LICENSE.txt`.
- **three.js** (threejs.org), MIT licence, in `vendor/three/`.
- The ACES tone-mapping fit is Stephen Hill's.
