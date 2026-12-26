class_name Binder
extends Resource
## Something to tie or stick two parts of a boat together with: fishing
## line, butcher's twine, a yo-yo string, sticky tape, super glue. Every
## lashing made with it adds its weight to the boat.
##
## Each holds the way the real thing does. String is tied: knocks and
## rough water work its knots loose, a little at a time. Tape is stuck:
## it holds firmly while it is dry, less and less as the join gets wet, and
## peels off once it is soaked. Glue sets hard: it never works loose and
## water does not pull it off, and it only goes if it is hit hard enough
## to snap, or if what it is stuck to gives way.

## What the kid calls it.
@export var display_name: String = ""
## Weight of one lashing, in kilograms.
@export_range(0.0, 0.002, 0.00001, "suffix:kg") var weight: float = 0.0001
## How much harder a knock a part can take when held on with this.
@export_range(0.2, 3.0, 0.05) var strength: float = 1.0
## How well its knots stay tight. Above 1 it takes more to work a part
## loose, below 1 it takes less.
@export_range(0.2, 3.0, 0.05) var grip: float = 1.0
## Never works loose: it holds, or it snaps clean off.
@export var brittle: bool = false
## Stuck on, not tied. It does not work loose, but water gets under it:
## its hold falls as the join gets wet, and it peels off once it is soaked.
@export var peels: bool = false
## How long a join made with it can be under water before it is soaked
## through. Only for something that peels.
@export_range(0.5, 120.0, 0.5, "suffix:s") var soak_time: float = 12.0
## How much of its hold is left when the join is soaked, just before it peels.
@export_range(0.0, 1.0, 0.01) var wet_hold: float = 1.0
## How much of the pull of water tearing past reaches the join. Glue that
## has set does not care about water at all.
@export_range(0.0, 1.0, 0.05) var water_pull: float = 1.0
## Watertight: a cup glued mouth down onto something with this is sealed
## and cannot fill. Glue is. String is not.
@export var seals: bool = false
## How much heavier a soaked lashing is, as a share of its dry weight.
@export_range(0.0, 3.0, 0.05) var soak_gain: float = 0.0
## How many lashings' worth the kid has for a day.
@export_range(0, 200, 1) var supply: int = 30
@export var color: Color = Color(0.9, 0.88, 0.8)
