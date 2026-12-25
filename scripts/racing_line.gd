class_name RacingLine
extends RefCounted
## The smoothest way round the track: wide into a corner, close to the inside,
## and wide out again. Opponents follow it. Track makes one when it's needed.

## How many slices apart the points being smoothed are, from coarse to fine.
const PASSES: Array[int] = [16, 8, 4, 2]
const ROUNDS: int = 50
## How hard the road may drop away under a car, in m/s². Gravity is 9.8.
const CREST_GRIP: float = 4.5
## Corners can be taken with more than real grip (see CarDynamics.corner_help). This is the
## part of it that the rivals and the braking line count on.
const CORNER_TRUST: float = 1.2

## How far to the right of the middle of the road the line is, at each slice.
var offsets: PackedFloat32Array
## How tightly the line turns at each slice (1 / radius).
var bends: PackedFloat32Array
## How sharply the road drops away over a hilltop at each slice (1 / radius).
var crests: PackedFloat32Array
var slice_length: float


func _init(points: PackedVector3Array, rights: PackedVector3Array,
		length: float, widest: float) -> void:
	slice_length = length
	var count := points.size()
	offsets.resize(count)
	bends.resize(count)
	crests.resize(count)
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
		var climb := before.y / before.length() - after.y / after.length()
		crests[i] = maxf(climb / ((before.length() + after.length()) / 2.0), 0.0)
		# Going over a hill is not a corner.
		before.y = 0.0
		after.y = 0.0
		bends[i] = before.angle_to(after) / ((before.length() + after.length()) / 2.0)


## The line's distance to the right of the middle, this far along the track.
func get_offset(along: float) -> float:
	var place := fposmod(along / slice_length, offsets.size())
	var slice := int(place) % offsets.size()
	return lerpf(offsets[slice], offsets[(slice + 1) % offsets.size()], place - floorf(place))


## The fastest sensible speed at each slice in m/s, slowing down in time for each corner.
## grip is sideways and braking backwards, both in m/s². A pace of 1 is the limit.
func get_speeds(grip: float, braking: float, fastest: float, pace: float) -> PackedFloat32Array:
	var count := bends.size()
	var speeds := PackedFloat32Array()
	speeds.resize(count)
	for i in count:
		var corner_speed := sqrt(grip * CORNER_TRUST / maxf(bends[i], 0.0001))
		# Any faster over a hilltop, and the car would take off.
		var crest_speed := sqrt(CREST_GRIP / maxf(crests[i], 0.0001))
		speeds[i] = minf(minf(corner_speed, crest_speed), fastest) * pace
	# Go backwards from each corner. Twice, because the track is a loop.
	for n in range(count * 2 - 1, -1, -1):
		var next := speeds[(n + 1) % count]
		speeds[n % count] = minf(speeds[n % count], sqrt(next * next + 2.0 * braking * slice_length))
	return speeds
