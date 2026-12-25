class_name CrowdPlan
extends Resource
## Where people stand, sit and walk beside a track. tools/place_people.gd makes one for every
## track, in resources/tracks/people/.

## Places of people who stand: x, y, z and the direction they look, in radians.
@export var standing: PackedVector4Array = []
## The same for people on seats. The place is where their feet are.
@export var sitting: PackedVector4Array = []
## Pavements: each one is a line of points that someone walks up and down.
@export var walks: Array[PackedVector3Array] = []
