class_name BoatMaterial
extends Resource
## What a boat (or boat part) is made of, as plain data.
##
## New materials such as bottle caps, sticks, wax and pennies are added by
## creating more of these in tuning.tres. No boat code needs to change.

## Name shown in debug text and, later, the build screen.
@export var display_name: String = "Material"

## Lift the soaked material keeps by itself, as a multiple of its dry
## weight. Above 1 it never truly sinks, however swamped (wood, foam, an
## empty can). Below 1 it goes down once the hull stops holding water out
## (wet paper, foil).
@export_range(0.0, 10.0, 0.05) var buoyancy: float = 2.5

## Dry weight in kilograms of a hull made from this material.
@export_range(0.001, 5.0, 0.001, "suffix:kg") var weight: float = 0.3

## 0 tumbles freely, 1 strongly resists tipping. Lowers the centre of mass
## and adds roll damping while the hull is wet.
@export_range(0.0, 1.0, 0.01) var stability: float = 0.5

## Sogginess gained per second while wet. 0 never soaks (wax, plastic).
@export_range(0.0, 1.0, 0.001, "suffix:/s") var soak_rate: float = 0.0
