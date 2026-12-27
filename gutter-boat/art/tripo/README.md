# Generated models

The models in `art/models/tripo/` were made from a written description
by Tripo's model generator, then fitted in Blender to the size, pivot and
facing of the model each one stands in for. The game uses them where there
is one with the right name, and falls back to the Blender or code-built
one where there is not. `generated_models` in the tuning resource (Street
scenery) turns them all off.

| Model | Stands in for | Triangles | Maps |
| --- | --- | --- | --- |
| `hydrant` | `art/models/props/hydrant.glb` | 12,000 | 1024 |
| `rock_a` to `rock_d` | the four rocks the kid sets down | 4,000 each | 1024 |
| `park_bench` | `art/models/props/park_bench.glb` | 10,500 | 1024 |
| `rubber_duck` | `art/models/props/rubber_duck.glb` | 7,800 | 512 |
| `soldier`, `dinosaur`, `snail` | the passengers built in code in `boat/part_look.gd` | 8,000 each | 512 |
| `ladybird` | the same | 8,000 | 256 |
| `house_a`, `house_b`, `house_c` | the three houses in `art/models/props/` | 16,000 to 18,000 each | 2048 |
| `car_body` | `car_body.glb` and its four wheels: this one is a whole car | 15,100 | 1024 |
| `lamp_post` | `art/models/props/lamp_post.glb` | 5,700 | 1024 |
| `wheelie_bin` | `art/models/props/wheelie_bin.glb` | 5,700 | 1024 |
| `fallen_branch`, `brick_heap`, `garbage_can` | nothing: `obstacles/snag.gd` builds plain ones in code when these are off | 7,800, 1,900 and 7,900 | 1024, 512, 1024 |

Each has a colour map, a normal map and one map holding occlusion,
roughness and metal. The physics has not changed: a passenger is still
the box its part says it is, a rock is still a ball, and the duck floats
as before. Only what is drawn is different.

A passenger's model is named after its part's `look` (`soldier`, not
`army_man`). To add one for another part or prop, put a fitted
`<name>.glb` in `art/models/tripo/`.

## The small things

Boat parts, junk, leaves, the frog, trees, hedge, flowers, pebbles, the
clay pipe mouth, the slabs round a burst main and the manhole cover came
in a later batch. They have their own scripts, because there are many and
they are tiny:

- `fit_small.py` has a table with one line for each: which download it
  comes from, how it is turned, its true size, and how many triangles and
  how big a picture it keeps. It welds a model before thinning it, so it
  does not tear along its seams, and fills the black gaps in its picture
  so they do not show as specks.
- The three leaves are photographed flat into one sheet,
  `art/textures/leaves.png`, and drawn on bent cards.
- `leaf_clump.py` makes sprigs of leaves for the trees and the hedge.
- `fit_frog.py` lays the frog flat and hangs its skin on bones, so
  `scenery/frog.gd` can fold its legs, kick them and tuck its arms back.

A part's model is `part_<look>`, a piece of junk is `junk_<kind>`. Paper,
tissue, the paper boat and its sail, ice, marbles, the glow stick, the
table tennis ball, clouds and grass stay in code: they fold, melt, glow
or number in the thousands.

## How they were made

1. `prompts.tsv` has the description each was made from. Each was one
   `text_to_model` task (model version `v3.1-20260211`, texture and PBR on,
   8,000 faces, 12,000 for the hydrant and the bench), about 20 to 25
   credits and a minute and a half each.
2. The finished file is a GLB of 3 to 8 MB with 2048 maps. `fetch.py`
   downloads one from the address the finished task gives.
3. `fit.py`, run inside Blender, turns it to face the right way, scales it
   to the right size, sets it down on the right pivot, shrinks the maps,
   thins the mesh where asked, and writes the game's copy. `fit_all.sh`
   has the line for each model. `measure.py` prints a model's size,
   triangles and maps.

The API key is not in this folder or anywhere in the project, and should
not be. Calls need it in an `Authorization: Bearer` header:

```
curl -H "Authorization: Bearer $TRIPO_API_KEY" -H "Content-Type: application/json" \
  -d '{"type":"text_to_model","prompt":"...","model_version":"v3.1-20260211","face_limit":8000,"texture":true,"pbr":true}' \
  https://api.tripo3d.ai/v2/openapi/task
curl -H "Authorization: Bearer $TRIPO_API_KEY" https://api.tripo3d.ai/v2/openapi/task/<task id>
```

## Colour, glow and one-piece models

A generated model is one mesh with its paint in its picture. The game
tints the picture where it used to recolour a "paint" surface
(`Props.tinted`), so anything that takes the game's colours is asked for
in white or pale grey: the car and the wheelie bin. The houses get a
thin wash of their street colour.

`fit.py` has three keys for this batch. `glow=1` makes a glow map from
the warm bright parts of the colour map (the bungalow's lamp-lit
windows) and paints dark glass there in the colour map, so the windows
can be turned on and off. `bleach=1` turns signal red to plain off-white:
the bungalow came with a red flag with lettering on it, which is now a
white cloth. `foot=1`, `reach=` and `wide=` put the lamp post's pivot
under its post, set how far its arm reaches and thin it.

The car's hubcaps and lamps take the tint with the paint, and its wheels
do not turn, because it is one piece.

## Which way things face

Blender's z is up and its -y is the game's +z.

| Model | Faces | Pivot |
| --- | --- | --- |
| Passengers | the game's -Z | the middle of the part |
| Rubber duck | the game's -Z | 27 mm above its lowest point, at the waterline |
| Hydrant | big nozzle toward +X, the road | the ground |
| Park bench | +Z, long side along X | the ground |
| Houses | front door toward +Z, the street | 0.2 m above the lowest point, the middle of the footprint |
| Car | -Z | the ground, under its middle |
| Lamp post | arm toward +X, its lantern's far end 2.55 m out | the ground, under the post |
| Wheelie bin | lid opening toward +Z, wheels at -Z | the ground |
| Fallen branch | broken end at -X, twigs at +X, 1.2 m long | its lowest point |
| Brick heap | any, 0.42 m across | its lowest point |
| Garbage can | lying along X, mouth at +X, 0.78 m long with its rubbish | its lowest point |
| Rocks | any | 0.52 above the lowest point, for a rock about 2.35 across that the game scales by `rock_radius` |

## Whose they are

They were generated on the project owner's Tripo account. What may be
done with generated models depends on that account's plan, so check its
terms before selling a game that ships them.
