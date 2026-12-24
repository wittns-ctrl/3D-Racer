class_name TrackPreview
extends Control
## Draws a track's shape for the menu, seen from above like the map in the race.

@export_range(1.0, 20.0, 0.5, "suffix:px") var road_thickness: float = 5.0

const ROAD_COLOR := Color(0.92, 0.94, 0.97)
## Empty space around the track, in pixels.
const MARGIN: float = 12.0
const POINTS: int = 240

var _outline: PackedVector2Array


func show_route(route: Curve3D) -> void:
	var flat := PackedVector2Array()
	for i in POINTS + 1:
		var spot := route.sample_baked(route.get_baked_length() * i / POINTS)
		# Left is +X in this game, so X is flipped to keep left turns going left.
		flat.append(Vector2(-spot.x, -spot.z))
	var area := Rect2(flat[0], Vector2.ZERO)
	for point in flat:
		area = area.expand(point)
	var room := custom_minimum_size - Vector2.ONE * MARGIN * 2.0
	var zoom := minf(room.x / area.size.x, room.y / area.size.y)
	_outline.clear()
	for point in flat:
		_outline.append((point - area.get_center()) * zoom)
	queue_redraw()


func _draw() -> void:
	if _outline.is_empty():
		return
	draw_set_transform(size / 2.0)
	draw_polyline(_outline, ROAD_COLOR, road_thickness, true)
