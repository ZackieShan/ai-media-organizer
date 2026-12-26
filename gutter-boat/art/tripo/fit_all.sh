#!/bin/bash
# fit_all.sh <folder of downloaded models> : fits each <name>.glb in that folder to the game and writes it to
# art/models/tripo/<name>.glb. Run from the project folder. One line per model: how it is turned, sized and set down.
from=$1
fit() { name=$1; shift; blender -b --python art/tripo/fit.py -- "$from/$name.glb" "art/models/tripo/$name.glb" name=$name "$@" 2>&1 | grep "^FIT"; }
fit hydrant yaw=45 fit=z:0.777 low=0 tex=1024
fit soldier yaw=90 fit=z:0.05 low=centre tex=512
fit dinosaur yaw=90 fit=z:0.04 low=centre tex=512
fit snail fit=z:0.018 low=centre tex=512
fit ladybird yaw=90 fit=z:0.004 low=centre tex=256
fit rubber_duck yaw=90 fit=z:0.086 low=-0.027 tex=512
fit rock_a fit=xy:2.35 low=-0.52 tex=1024 tris=4000
fit rock_b fit=xy:2.35 low=-0.52 tex=1024 tris=4000
fit rock_c fit=xy:2.35 low=-0.52 tex=1024 tris=4000
fit rock_d fit=z:1.45 low=-0.52 tex=1024 tris=4000
fit park_bench yaw=-90 fit=x:1.6 low=0 tex=1024
