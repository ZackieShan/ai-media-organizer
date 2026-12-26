class_name Binder
extends Resource
## Something to tie or stick two parts of a boat together with: fishing
## line, butcher's twine, a yo-yo string, super glue. Every lashing made
## with it adds its weight to the boat.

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
## Watertight: a cup glued mouth down onto something with this is sealed
## and cannot fill. Glue is. String is not.
@export var seals: bool = false
## How much heavier a soaked lashing is, as a share of its dry weight.
@export_range(0.0, 3.0, 0.05) var soak_gain: float = 0.0
## How many lashings' worth the kid has for a day.
@export_range(0, 200, 1) var supply: int = 30
@export var color: Color = Color(0.9, 0.88, 0.8)
