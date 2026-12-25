class_name FlowSample
extends RefCounted
## What the water is doing at one spot. Returned by FlowField.

## Distance along the gutter, in metres from the top of the block.
var distance: float = 0.0
## Offset from the curb face out toward the road.
var offset: float = 0.0
## World height of the ground here.
var ground_y: float = 0.0
## World height of the water surface here, waves included.
var surface_y: float = 0.0
## Water depth here. Zero where the ground is dry.
var depth: float = 0.0
## Current velocity here. Zero where the ground is dry.
var velocity: Vector3 = Vector3.ZERO
## How tall the waves are running here. Zero on still or dry ground.
var wave_height: float = 0.0
## Which way the water surface climbs here and how steeply: a level
## vector whose length is the rise in metres per metre. Zero on dry ground.
var slope: Vector3 = Vector3.ZERO
## How hard the bed is churning the water here (the shear speed, in metres
## a second). Fast thin water over a rough bed churns most.
var churn: float = 0.0
