class_name OrigamiFold
extends Resource
## One page of the origami book: a thing to fold from a sheet of paper,
## and how it behaves on the water once it is folded. The steps of the
## fold are in OrigamiSteps under the same name; the numbers here are
## the folded thing's real size and weight, for the inspector.

enum Shape {
	## The pointed boat with a peak in the middle.
	BOAT,
	## A paper hat, set down on its brim like a tent.
	HAT,
	## A tall cup, narrow at the bottom.
	CUP,
	## A long low boat with a deck over each end.
	SAMPAN,
	## A square box with straight sides.
	BOX,
}

## What the kid calls it.
@export var display_name: String = ""
## One or two sentences on the page about what it is like on the water.
@export_multiline var blurb: String = ""
## What the report says the kid found out by sailing it.
@export_multiline var lesson: String = ""
## Which hull is built for it.
@export var shape: Shape = Shape.BOAT
## True if it is folded from a square. Otherwise from a whole sheet.
@export var from_a_square: bool = false
## Length of the folded thing, bow to stern.
@export_range(0.02, 0.4, 0.001, "suffix:m") var length: float = 0.15
## How wide it is.
@export_range(0.02, 0.4, 0.001, "suffix:m") var beam: float = 0.065
## How high its sides stand.
@export_range(0.005, 0.2, 0.001, "suffix:m") var side: float = 0.026
## Weight of the paper in it, dry.
@export_range(0.0005, 0.02, 0.0001, "suffix:kg") var weight: float = 0.005
## 0 tumbles freely, 1 strongly resists tipping.
@export_range(0.0, 1.0, 0.01) var stability: float = 0.6
## How well its folds lock one another, from 0 (a single crease that opens
## as soon as it is damp) to 1 (layers tucked into each other, which hold
## until the paper is nearly soaked).
@export_range(0.0, 1.0, 0.01) var locks: float = 0.5
## How much more or less wind it catches than its side alone would.
@export_range(0.1, 5.0, 0.05) var wind_catch: float = 1.0
## Which gutter its torn page is caught in: 1 for the first. 0 for a page
## that is in the book from the start.
@export_range(0, 10, 1) var page_gutter: int = 0
