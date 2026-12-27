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
   something is wrong with their skin. There is a card on their table.
3. **The glass lift** arrives once you have been to the food court: a tone from
   beside the fountain, and a lit sign over its door. You press a button. It goes
   down about fifty floors, then sideways.
4. **The concourse.** A hundred storefronts; you cannot see the end of it. Part of
   the way along the mall closes: the gates come down behind you, the lamps go out
   row by row, and everyone who was shopping is standing in the dark between you and
   the one sign still lit.
5. **The escalator** takes far too long and gets steeper. You do not look down.
6. **Upstairs:** a wall of windows with an ocean behind the mall and no door to
   it, and a wave as tall as a skyscraper that does not move. A cinema showing
   one film: everything you have seen, through your own eyes. A department store
   where the shoppers never see you and the staff do: four smiling employees who
   are never seen to move. They are standing behind you when you turn round, and
   every few seconds one of them is suddenly in front of your face, asking brightly
   whether you are finding everything alright.
7. **Out the back:** a break room where everyone stands up; a staff hallway and a
   voice through the wall; then the bathroom.
8. **The bathroom** is a maze of filthy stalls with no end. Most have no doors. A few
   do, and each door has a mark on it and a sound behind it; the mark you were shown
   on the way in is the one to look for. Behind the right one is something you can
   flush, and all of it comes back up: the floor rises, toilets start to grow out of
   the walls and the ceiling, and the light goes bad. Wrong doors are locked, burst,
   or have somebody sitting behind them. The third right door opens on a hospital.
9. **A hospital hallway** that widens into **an airport**. You have a flight to catch
   and no ticket. A machine prints one with only a mark on it, and one gate has the
   same mark.
10. **A door with daylight round its edges:** the beach, an amusement park running
   with nobody at the controls, a hotel with a party on the top floor. A bell on a
   post by the rails.
11. **The trolley** comes when you ring it. Everyone on board applauds. It takes you round the building
    to a door you have not tried.
12. **Your elementary school.** Your classroom, your desk. The loudspeaker calls
    you to the office. Between two banks of lockers there is a door you do not
    remember.
13. **The office, and the tests.** Here the look changes: the haze, the grain and
    the softness of the dream stop at the door. A windowless back office from
    the end of the 1980s: painted block, a wall of walnut-print panelling, loop
    carpet, a drop ceiling with one tube working, a steel desk under a desk
    lamp. The furniture is photographed, and the two adults in the room are the
    only people in the dream with faces: a friendly teacher in a pink cardigan
    behind the desk, and a man in a black suit from the government, who sits
    by the wall and says nothing. The teacher's lines are spoken aloud, and it is
    her voice on the school loudspeaker that calls you in. You see it from the
    height of a third grader: the desk top is at your chest and the adults
    look down at you. You sit down and
    are given a paper cup of something pink that tastes of bubblegum (the same
    cup is on the family's table in the food court), then four tests:
    **hearing** (headphones: which ear was the tone in? They get quieter, and
    the last two are never played), **cards** (say what is on a card you cannot
    see; the last one is blank), **photographs** (which of
    these two did you see first? They are pictures the game took through your own eyes
    as you walked, and the last pair has this room in it), and **lights** (watch a board of nine lamps and repeat the order).
    Nobody tells you how you did.

**The dream was the first half of the tests.** Everything they ask was shown to you
on the way: the seven cards are on tables, doors, coat hooks and signs, in order; the
tones came from places you were meant to go; the arcade machine that plays by itself
plays the lights. If you noticed, you can pass.

**It ends four ways.** You pass; you fail; you refuse the drink; or, from the second
dream on, you find the door with a red lamp over it and see the room from the other
side of the glass. "Begin again" is not the same dream: the cards and the pattern are
new, the staff know how you did last time, and a man in a black suit is standing
somewhere in the crowd.

The people in the mall have no faces. Captions are short and in the game's own words.

## Play

There are two versions of the same dream, built from the same Blender world.

### The desktop version (Godot 4)

This is the one to play on a PC with a real graphics card. It was set up for a
fast one (an RTX 4090 class card) and starts at its highest picture quality.

1. Install **Godot 4.8** (standard build, not .NET) from godotengine.org.
2. Open `project.godot` with it. The first time, Godot imports the models,
   textures and sounds; that takes a minute or two.
3. Press **F5**.

Or from a terminal, in this folder:

    godot --path . --import      # once
    godot --path .

| | |
|---|---|
| walk | `W A S D` or arrow keys, or a gamepad's left stick |
| look | mouse (click to capture it), or the right stick |
| use | `E`, `Enter`, a click, or the gamepad's A button |
| hurry | `Shift`, or the right trigger |
| pause | `Esc`, or Start |
| full screen | `F11` |

**The dream is saved** at the start of every place, with your clues, so *Continue* on
the title screen takes you back to where you were. *Start this place again* is in the
pause menu. **Options** (title and pause) has the volume, mouse speed, up-and-down
inverted, width of view, and *Write sounds down*, which puts the tones that point the
way on the screen as words with a direction, for playing without sound.

**Picture quality** is a row of links on the title screen: Ultra, High, Medium,
Low. The choice is remembered. Ultra is full-resolution screen-space
reflections, the heaviest ambient occlusion and indirect light settings, an
8192 sun shadow map, fine volumetric fog and a full-size water mirror.

Options after `--` on the command line: `--stage=<mall|ride|hall|upper|bath|hosp|beach|school|office|watch>`
(start somewhere else), `--quality=<ultra|high|medium|low>`, `--scale=0.75`
(render the 3-D view at a fraction of the window), `--auto` (skip the title),
`--dream=2` (which dream this is), `--last=pass|fail|refuse` (how the last one ended),
`--continue` (straight back into the saved dream). A run started with any of the others
neither reads nor writes the save, unless `--save` is given too.

Skips for development, each with its `--stage`: `--o.escalator=1` (hall: start
at the escalator), `--o.closing=1` (hall: just before the mall closes),
`--o.at=dept|cinema|hall` (upper), `--o.at=airport` (hosp), `--o.trolley=1` (beach: the
trolley comes at once), `--o.wake=1` (school: as it is after you refuse),
`--o.test=drink|tones|cards|photos|lights|done|loop` (office: start seated at that test).

**A player that plays it by itself**, to check that every ending can still be reached
(no window needed; about eight minutes of play, faster than that to run):

    godot --headless --path . --fixed-fps 60 -- --bot=pass     # or fail, refuse, watch

It prints how long each place took and leaves with an error if the dream did not end
the way it was asked to. `--until=<stage>` stops it early.

The tests are answered with the mouse on a small form, or from the keyboard:
E for the drink, A / D or the arrow keys for an ear, 1 to 5 for a card, 1 or 2 for a
photograph, 1 to 9 for a lamp. A gamepad uses the shoulder buttons for the ears and the d-pad and
A for the rest.

To make a stand-alone program, use Godot's *Project > Export* (it downloads the
export templates the first time).

### The browser version (three.js)

The first version, and still here. It is static files, but browsers won't load
modules from `file://`, so serve this folder (the one with `index.html` in it):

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
| `assets/lightmap_A…F.webp` | baked light for the six lightmap atlases (plus half-size copies) |
| `assets/models/` | photographed furniture for the office (Poly Haven, CC0) |
| `assets/people/tripo/` | the crowd, the store's two employees, and the teacher and the government man in the office (generated with Tripo) |
| `assets/probes.webp` | one panorama per room, for reflections |
| `assets/world.json` | zones, colliders, signs, where the people are, the paths things move on |

    pip install bpy pillow numpy
    python3 tools/get_scans.py          # the scanned floors and walls, from Poly Haven
    python3 tools/get_models.py         # the office's photographed furniture (already in assets/models)
    python3 tools/get_fabrics.py        # the cloth the two adults wear (already in assets/people/fabric)
    python3 tools/make_water.py         # sea-surface maps for the wave and the sea
    cd blender
    python3 build_mall.py --res 4096 --samples 48 --prop-samples 96
    #   --only mall,lift,hall,esc,upper,bath,hosp,shore,school,office    build some clusters only
    #   --atlases F                                                bake these lightmaps only, keep the others
    #   --no-bake                                                  geometry only, in seconds
    #   --fio /path/to/Fio                                         where the prop library is

**The crowd** is six people in the clothes and hair of about 1990 (a flannel shirt and
a mullet, a windbreaker, a big perm and a colour-block sweatshirt, a denim jacket, a
striped t-shirt, a side ponytail), detailed in everything but the face: the front of
each head is smooth skin. They were generated by Tripo (see below) and live in
`assets/people/tripo/` as `man_a`, `man_b`, `woman_a`, `woman_b`, `boy` and `girl`,
each with three clips: Tripo's walk (arms brought down to the sides), standing and
sitting.

Under them are the first crowd, which the game falls back to when one of those files
is missing (or with `--lite=oldcrowd`): `blender/people.py` makes six plain bodies
from the MakeHuman base mesh, dressed and given hair by the script, faces smoothed
away, with a 21-bone skeleton and eight animation clips each (idle, walk, browse,
sit, eat, stand up, applaud, drive).

    git clone https://github.com/makehumancommunity/makehuman
    python3 blender/people.py --mh /path/to/makehuman

**The crowd** never looks at you, and more of it walks than stands. Once you have
looked at one of them and they leave your view, they are gone when you look back;
they turn up again later somewhere you are not looking (`update` in
`native/people.gd`). The family in the food court, the break room and the trolley's
passengers have parts to play and stay.

**The two adults in the office, the department store's two employees and the crowd**
(`assets/people/tripo/`) were generated and
rigged by Tripo (tripo3d.ai) from a written description of each. Tripo's files
(about 70 MB and a million and a half triangles each; not in the repository) go in
`blender/cache/tripo/` as `teacher.glb`, `agent.glb`, `clerk_f.glb`, `clerk_m.glb` and
the six crowd names, and
`blender/tripo_people.py` makes the game's versions: a real height, a seventh of the
triangles (a twentieth for the crowd) with the detail kept as a normal map. The four
with faces are sat down (the office) or stood with a slight lean (the store), with one
breathing clip, and the game turns their heads to follow you (`spawn_scan` in
`native/people.gd`). The crowd's files are Tripo's walk animation of each figure
(its first rig version, `animate_retarget` with `preset:walk`, in place); the script
keeps that walk and adds the standing and sitting clips. If the four are
missing, faceless people stand in for them.

    python3 blender/tripo_people.py [--only teacher] [--preview DIR]

**Godot draws the desktop version** (`native/`, Forward+ on Vulkan). The light
is still Blender's: the Cycles lightmaps are handed to the engine as its own
lightmaps, so everything the engine adds works on top of path-traced light.

| | |
|---|---|
| Procedural noise | Any surface that left Blender as one flat colour is broken up by 3-D noise in the shader (`native/shaders/surface.gdshaderinc`), and tiled textures get a slow large-scale drift so they do not repeat. |
| Normal mapping | Textured surfaces carry normal maps made from their height; flat-coloured ones get relief from the same noise as their grain. |
| Roughness maps | Textured surfaces carry roughness maps; the grain also shifts roughness. Wet sand at the waterline turns glossy. |
| Ambient occlusion | Baked into the lightmaps, plus the engine's screen-space ambient occlusion and screen-space indirect light for contact shading and for the people, who are not in the bake. |
| Soft sun shadows | On the beach the sun is a real light with cascaded, soft-edged shadows. |
| Light through thin things | Flags, parasols, leaves and paper pass the light that falls on their far side; skin scatters it under the surface. |
| Reflections | One box-projected reflection probe per room, screen-space reflections on top, and a planar mirror (a second camera under the water) for the sea and the fountain. |
| Water caustics | The sand under the shallows and the fountain's basin are lit by a caustic pattern computed from the curvature of a rippled surface. |
| Fresnel rim light | People and loose objects pick up the room's light along their edges. |
| Emissive bloom | Lamps, signs, screens and windows are brighter than white and glow. Every lamp in the build is also a real area light for whatever moves under it. |
| ACES tone mapping | The frame is kept in linear HDR, tone-mapped with the ACES curve, then graded, grained and vignetted (`native/shaders/post.gdshader`). |
| Volumetric fog | The haze in the long rooms is a lit volume, not a colour fade. |

Other parts: the stall door really does open on the hospital (a second camera
drawn into the doorway), endless spaces are the same cell laid out again and
again around you, and the signs' letters turn into shapes as you look.

| file | what |
|---|---|
| `native/main.gd` | the game: player, camera, grade, stages, picture quality |
| `native/world.gd` | loads `mall.glb`, the lightmaps, lamps and probes; makes the materials |
| `native/stages.gd` | the dream itself: one stage per place, in order |
| `native/clues.gd` | what is hidden in the dream for the tests to ask about: the seven cards, the light pattern, the tones |
| `native/bath.gd` | the bathroom: the maze, its doors, and how it gets worse (`native/shaders/grime.gdshader`, `sludge.gdshader`) |
| `native/tests.gd` | the office at the end: the drink, hearing, cards, photographs, lights, and the endings |
| `native/watch.gd` | the other side of the glass |
| `native/bot.gd` | the player that plays by itself |
| `native/shaders/person_real.gdshader` | the two adults in the office: photographed cloth, skin, hair |
| `native/people.gd` | the people |
| `native/ui.gd` | the title screen, menus and captions, in system fonts |
| `native/audio.gd` | room tone, footsteps, voices |
| `native/mirror.gd`, `native/view.gd` | the water mirror and the doorway camera |
| `native/signs.gd` | the signs you cannot read |
| `tools/get_tex.py`, `tools/make_tex.py` | the surfaces retextured after the build, `assets/tex/`: the first generates the materials listed in `tools/tex_src/tex.json` with Layer (costs credits; they are already in `tools/tex_src/`), the second sizes and colours them. `native/world.gd` puts them on by material name (`--lite=oldtex` shows the build's own) |
| `tools/get_art.py`, `tools/make_art.py` | the pictures, `assets/art/*.jpg`: the first generates the ones listed in `tools/art_src/art.json` with Layer (costs credits; they are already in `tools/art_src/`), the second sizes them |
| `native/art.gd` | hangs them: backlit posters between the shop fronts, the papers on the office cork board |
| `tools/get_sfx.py`, `tools/make_sfx.py` | the recorded sounds, `assets/audio/sfx_*.wav`: the first generates the recordings listed in `tools/sfx_src/sounds.json` with Layer (costs credits; they are already in `tools/sfx_src/`), the second trims, loops and levels them. `sfx_X` plays in place of the synthesised `synth_X` |
| `tools/make_voices.py` | makes the teacher's spoken lines, `assets/audio/voice_*.wav`, from the recordings in `tools/voice_src/` (needs ffmpeg, numpy) |
| `tools/make_audio.py` | makes the synthesised sounds in `assets/audio/synth_*.wav` (`python3 tools/make_audio.py`, needs numpy) |
| `blender/relight.py` | bakes the light of a few floors again from the saved `blender/mall.blend`, without the rest |
| `blender/fixtures.py` | lists every lamp in the build as `assets/lights.json` |

The desktop version has so far only been run with a software renderer, without a
graphics card: it starts, every stage loads and draws, but the screen-space
effects, the volumetric fog and the anti-aliasing have not been seen running,
and brightness and fog were matched to the browser version by eye from still
frames. Expect to tune the numbers in `native/stages.gd` (each stage's `grade`)
and `native/world.gd` on a real card.

**three.js draws the browser version** (`engine.js`), as a physically based
renderer with the same baked light, and the same list of effects done by hand in
its shaders. `stages.js` is the dream, `people.js` moves the people, `audio.js`
mixes the sound.

## Credits

- **MakeHuman** base mesh (makehumancommunity.org), CC0.
- **Fio** by Rufus Pearce (https://github.com/ViciousSquid/Fio), MIT licence:
  period props (chairs, clocks, signs, plants and the like), a curtain texture
  and the ambient sound samples in `assets/audio/` are taken from its asset
  packs and converted. The licence is in `licenses/Fio-LICENSE.txt`.
- **Poly Haven** (polyhaven.com), CC0: the mall's marble and granite floor tiles, terrazzo,
  painted plaster, stucco, wood, sand, asphalt and concrete are photographic scans from its
  texture library, recoloured for this mall; `assets/sky.hdr` is its sky panorama
  "Kloofendal 48d Partly Cloudy (Pure Sky)". The office's carpet, block wall and
  panelling are its scans too; its furniture (`assets/models/`: the steel desk, chairs,
  shelves, desk lamp, television, cassette player and the rest) is its 3-D models, used
  as they are; and the two adults' clothes are its cloth scans (`assets/people/fabric/`).
- **Layer** (layer.ai): the teacher's voice and the two store employees' are generated speech,
  made with its text-to-speech tool (ElevenLabs library voices), then trimmed and treated by
  `tools/make_voices.py`. The
  mall, sea, fairground and party ambiences, the mall's background music, footsteps, the lift,
  chimes, the trolley bell, applause and the sounds of the office (door, chair, cup, headphones,
  tape recorder, cards, pencil) are generated with its sound-effect and music tools. The
  pictures in `assets/art/` (the mall's advertising posters, the children's drawings and papers on
  the office cork board, the back of the test cards, the photograph on the title page, and the menus' pictures: the
  small icons on the windows and boxes, the title page's background and the cup in its advertisement) are
  generated with its image tool. None of them shows a real product, place or person. The
  carpets, the stocked shelving in the shops, the vinyl and ceramic tiles, the ceiling tiles,
  the beach sand and the school's brick (`assets/tex/`) are generated with its image and
  material tools: a photograph of each surface, made into a repeating material with relief.
- **Tripo** (tripo3d.ai): the teacher and the government man in the office, the department
  store's two employees, and the six people of the crowd were generated, rigged and (the crowd) given their walk
  with its text-to-3D service. They are invented people, not likenesses.
- The mall's architecture (two storeys round an open middle, white walls, a bare trussed
  roof with peaked skylights, a chandelier in the centre court) is modelled on the
  Crystal Mall in Waterford, Connecticut. No shop in the game is a real one.
- **Godot Engine** (godotengine.org), MIT licence: the desktop version runs on it.
- **three.js** (threejs.org), MIT licence, in `vendor/three/`.
- The ACES tone-mapping fit is Stephen Hill's.
