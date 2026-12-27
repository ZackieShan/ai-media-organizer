shader_type spatial;
render_mode cull_disabled;
// A growing thing whose look comes from its picture: the generated trees,
// the hedge and the flowers. It moves in the wind like the rest. A flower's
// petals take the colour each flower was given: whatever in the picture is
// neither green nor a yellow heart.

#include "foliage_pictured.gdshaderinc"
