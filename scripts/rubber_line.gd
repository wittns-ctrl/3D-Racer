class_name RubberLine
## Makes the dark rubber that builds up in braking zones and on the inside of corners,
## along the racing line. Track and ModelTrack add it to the road.

const MATERIAL: Material = preload("res://materials/track/tire_rubber.tres")
## The left and right wheels run this far from the racing line.
const WHEEL_SIDE: float = 0.85
const STRIP_WIDTH: float = 0.75
## A corner with this bend (1 / radius) starts to collect rubber, and with this one it
## is black.
const START_BEND: float = 0.006
const FULL_BEND: float = 0.022
## Rubber starts this far before a corner, where cars brake, and ends this far after it.
const BRAKING_LENGTH: float = 55.0
const EXIT_LENGTH: float = 25.0
## Height above the road.
const HEIGHT: float = 0.012


## find_height gives the height of the road at a place, for roads that aren't flat.
static func make(track: Track, find_height: Callable = Callable()) -> MeshInstance3D:
	var line := track.get_racing_line()
	var amounts := _get_amounts(line)
	var count := amounts.size()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wheel: float in [-WHEEL_SIDE, WHEEL_SIDE]:
		var last: Array[Vector3] = []
		for i in count + 1:
			var slice := i % count
			if amounts[slice] <= 0.01:
				last.clear()
				continue
			var along := slice * line.slice_length
			var middle := line.offsets[slice] + wheel
			var edges: Array[Vector3] = []
			for side: float in [-0.5, 0.5]:
				var spot := track.get_spot(along, middle + side * STRIP_WIDTH)
				if find_height.is_valid():
					spot.y = find_height.call(spot)
				edges.append(track.to_local(spot) + Vector3.UP * HEIGHT)
			if not last.is_empty():
				_add_piece(tool, last, edges, (i - 1) * line.slice_length, i * line.slice_length,
						amounts[posmod(i - 1, count)], amounts[slice])
			last = edges
	var strip := MeshInstance3D.new()
	strip.name = "Rubber"
	strip.mesh = tool.commit()
	strip.material_override = MATERIAL
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return strip


static func _get_amounts(line: RacingLine) -> PackedFloat32Array:
	var count := line.bends.size()
	var amounts := PackedFloat32Array()
	amounts.resize(count)
	for i in count:
		amounts[i] = smoothstep(START_BEND, FULL_BEND, line.bends[i])
	# Twice round, because the track is a loop.
	for n in range(count * 2 - 1, -1, -1):
		var before := amounts[(n + 1) % count] - line.slice_length / BRAKING_LENGTH
		amounts[n % count] = maxf(amounts[n % count], before)
	for n in count * 2:
		var after := amounts[posmod(n - 1, count)] - line.slice_length / EXIT_LENGTH
		amounts[n % count] = maxf(amounts[n % count], after)
	return amounts


static func _add_piece(tool: SurfaceTool, from: Array[Vector3], to: Array[Vector3],
		start: float, end: float, from_amount: float, to_amount: float) -> void:
	var corners := [
		[from[0], Vector2(0.0, start), from_amount], [to[0], Vector2(0.0, end), to_amount],
		[to[1], Vector2(1.0, end), to_amount], [from[1], Vector2(1.0, start), from_amount],
	]
	for n: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(Vector3.UP)
		tool.set_uv(corners[n][1])
		tool.set_color(Color(corners[n][2], 0.0, 0.0))
		tool.add_vertex(corners[n][0])
