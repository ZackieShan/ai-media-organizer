#!/bin/bash
# fit_all.sh <folder of downloaded models> : fits each <name>.glb in that folder to the game and writes it to
# art/models/tripo/<name>.glb. Run from the project folder. One line per model: how it is turned, sized and set down.
from=$1
fit() { name=$1; shift; blender -b --python art/tripo/fit.py -- "$from/$name.glb" "art/models/tripo/$name.glb" name=$name "$@" 2>&1 | grep "^FIT\|^GLOW\|^BLEACH"; }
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
fit house_a yaw=-90 fit=z:7.2 low=-0.2 tex=2048 bleach=1 glow=1
fit house_b yaw=-90 fit=z:9.5 low=-0.2 tex=2048
fit house_c yaw=-90 fit=z:8.5 low=-0.2 tex=2048
fit car_body yaw=90 fit=y:4.0 low=0 tex=1024
fit lamp_post yaw=-90 fit=z:6.0 low=0 foot=1 reach=2.55 wide=0.65 tex=1024
fit wheelie_bin fit=z:1.07 low=0 tex=1024
fit fallen_branch yaw=90 fit=xy:1.2 low=0 tex=1024
fit brick_heap fit=xy:0.42 low=0 tex=512
fit garbage_can fit=xy:0.78 low=0 tex=1024
fit pool fit=xy:3.4 low=0 tex=1024
fit wash_bucket fit=z:0.36 low=0 tex=512
