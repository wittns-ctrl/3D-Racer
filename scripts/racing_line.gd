class_name RacingLine
extends RefCounted
## The smoothest way round the track: wide into a corner, close to the inside,
## and wide out again. Opponents follow it. Track makes one when it's needed.

## How many slices apart the points being smoothed are, from coarse to fine.
const PASSES: Array[int] = [16, 8, 4, 2]
const ROUNDS: int = 50

## How far to the right of the middle of the road the line is, at each slice.
var offsets: PackedFloat32Array
## How tightly the line turns at each slice (1 / radius).
var bends: PackedFloat32Array
var slice_length: float


func _init(points: PackedVector3Array, rights: PackedVector3Array,
		length: float, widest: float) -> void:
	slice_length = length
	var count := points.size()
	offsets.resize(count)
	bends.resize(count)
	var line := points.duplicate()
	for gap in PASSES:
		for n in ROUNDS:
			for i in count:
				# Where this point must be for the turn to be as even as possible.
				var near := line[i - gap] + line[(i + gap) % count]
				var far := line[i - 2 * gap] + line[(i + 2 * gap) % count]
				var smooth := (near * 4.0 - far) / 6.0
				var move := (smooth - line[i]).dot(rights[i]) * 0.6
				offsets[i] = clampf(offsets[i] + move, -widest, widest)
				line[i] = points[i] + rights[i] * offsets[i]
	for i in count:
		var before := line[i] - line[i - 3]
		var after := line[(i + 3) % count] - line[i]
		bends[i] = before.angle_to(after) / ((before.length() + after.length()) / 2.0)


## The line's distance to the right of the middle, this far along the track.
func get_offset(along: float) -> float:
	var place := fposmod(along / slice_length, offsets.size())
	var slice := int(place) % offsets.size()
	return lerpf(offsets[slice], offsets[(slice + 1) % offsets.size()], place - floorf(place))
