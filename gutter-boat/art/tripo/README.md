# Generated models

Eleven models in `art/models/tripo/` were made from a written description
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

Each has a colour map, a normal map and one map holding occlusion,
roughness and metal. The physics has not changed: a passenger is still
the box its part says it is, a rock is still a ball, and the duck floats
as before. Only what is drawn is different.

A passenger's model is named after its part's `look` (`soldier`, not
`army_man`). To add one for another part or prop, put a fitted
`<name>.glb` in `art/models/tripo/`.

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

## Which way things face

Blender's z is up and its -y is the game's +z.

| Model | Faces | Pivot |
| --- | --- | --- |
| Passengers | the game's -Z | the middle of the part |
| Rubber duck | the game's -Z | 27 mm above its lowest point, at the waterline |
| Hydrant | big nozzle toward +X, the road | the ground |
| Park bench | +Z, long side along X | the ground |
| Rocks | any | 0.52 above the lowest point, for a rock about 2.35 across that the game scales by `rock_radius` |

## Whose they are

They were generated on the project owner's Tripo account. What may be
done with generated models depends on that account's plan, so check its
terms before selling a game that ships them.
