shader_type spatial;
render_mode cull_disabled;
// The same as foliage_pictured for a plant whose leaves are cut out of its
// picture (the scanned ferns, nettles and bushes). On its own because
// cutting out costs more to draw.

#define CUT
#include "foliage_pictured.gdshaderinc"
