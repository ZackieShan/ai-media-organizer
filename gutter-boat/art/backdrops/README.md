# Backdrops

The far-off trees and roofs that stand round a street: one wide picture,
hung on a ring-shaped wall by `scenery/scenery.gd` (`_build_backdrop`) and
drawn by `scenery/backdrop.gdshader`, which fades it out upward into the
real sky. The wall lays the picture forward and then mirrored in turn, so
the picture does not have to tile.

Which picture a gutter uses is the tuning number `backdrop` (the file name
here without its ending; empty for none). `backdrop_tint` darkens it for
the night gutters.

| File | Used by | Made from this description |
|---|---|---|
| `suburb_rain.jpg` | every gutter unless it says otherwise | A very wide, low panoramic photograph for a game backdrop: the far side of a quiet American suburb seen from a distance on an overcast rainy day. A continuous band of distant leafy trees, house rooftops with chimneys and a few utility poles along the bottom two thirds, fading into soft grey haze, with plain pale overcast sky above. Flat even light, no sun, no people, no cars, no text. The left and right edges match so the image tiles seamlessly side to side. Photorealistic. |
| `suburb_sun.jpg` | Car wash Saturday | A very wide, low panoramic photograph for a game backdrop: the far side of a quiet American suburb seen from a distance on a bright sunny summer morning. A continuous band of distant leafy green trees, house rooftops with chimneys and a few utility poles along the bottom half, a little warm haze in the distance, with a plain clear pale blue sky above and no clouds. No people, no cars, no text. The left and right edges match so the image tiles seamlessly side to side. Photorealistic. |
| `city_rain.jpg` | Main Street | A very wide, low panoramic photograph for a game backdrop: the skyline of an old American city seen from a street on a dark rainy overcast day: a continuous band of distant mid-rise brick and stone buildings, water towers, a few taller towers fading into mist, some lit windows, along the bottom half, with a plain flat pale grey sky above. No people, no cars, no text. Photorealistic. |
| `country_rain.jpg` | The farm lane | A very wide, low panoramic photograph for a game backdrop: open farm country seen from a lane on a rainy overcast day: a continuous band of distant rolling green fields, hedgerows, scattered trees, a far red barn and a silo, low wooded hills fading into mist, along the bottom half, with a plain flat pale grey sky above. No people, no cars, no text. Photorealistic. |
| `mountain_rain.jpg` | The mountain road | A very wide, low panoramic photograph for a game backdrop: a mountain valley seen from a road on a rainy overcast day: a continuous band of steep dark pine forest slopes and grey rocky peaks with low cloud drifting through them, fading into mist, along the bottom half, with a plain flat pale grey sky above. No people, no cars, no text. Photorealistic. |

All were made with Layer's image generator (model `gpt-image-2.6-sunburst`,
1536 x 512, about 1.3 Creative Units each) and saved as JPEG. To add one,
make a picture three times as wide as it is tall with the horizon about a
third of the way up and plain sky above, save it here, and name it in a
gutter's `backdrop`.

A picture whose trees or peaks stand taller needs `backdrop_height`,
`backdrop_fade_from` and `backdrop_fade_to` set in its gutter, so that the
fade starts above them.
