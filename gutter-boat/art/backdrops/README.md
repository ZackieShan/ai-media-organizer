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

Both were made with Layer's image generator (model `gpt-image-2.6-sunburst`,
1536 x 512, about 1.3 Creative Units each) and saved as JPEG. To add one,
make a picture three times as wide as it is tall with the horizon about a
third of the way up and plain sky above, save it here, and name it in a
gutter's `backdrop`.
