class_name Gutter
extends Resource
## One gutter to sail: a street with its own shape, its own storm and its
## own trouble. The game works through them in the order they are listed in
## the tuning resource. Getting a boat to the storm drain opens the next.
##
## A gutter is the shared tuning with some numbers changed, a path for the
## street to follow, and a list of things this street does not have.

## A short name that never changes. Players' books keep their progress by
## it, so the gutters can be put in any order in the tuning resource.
@export var id: StringName = &""
## What the kid calls this street.
@export var display_name: String = ""
## A line about it, shown at the build bench.
@export_multiline var blurb: String = ""
## The line the foot of the curb follows, falling downstream. Leave empty
## to use the path drawn in the street scene.
@export var path: Curve3D
## Tuning numbers that are different on this street: the name of the
## number, and its value here. Move a thing by changing its distance.
@export var changes: Dictionary[StringName, Variant] = {}
## Things in the main scene this street does not have, by node name.
@export var without: Array[StringName] = []
## The kind of boat part won by getting a boat to the storm drain here, by
## its name in the tuning resource's parts. Empty for none.
@export var prize: StringName = &""
