@tool
class_name BarrierPlan
extends Resource
## Where the red and white barriers of a big track stand. tools/build_barriers.py makes one for
## every track, in resources/tracks/barriers/.

## The foot of each barrier, on the side of the road, all the way round.
@export var left: PackedVector3Array = []
@export var right: PackedVector3Array = []
## Small things that stood in the way: two opposite corners of each one, and its material.
## track_import.gd leaves them out of the model.
@export var taken_places: PackedVector3Array = []
@export var taken_materials: PackedStringArray = []
