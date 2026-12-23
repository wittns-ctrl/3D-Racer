class_name MiniMap
extends Control
## A small map of the track, with a dot for every car. It is seen from above,
## with the direction of the start straight pointing up.

@export_range(1.0, 20.0, 0.5, "suffix:px") var road_thickness: float = 5.0
@export_range(1.0, 20.0, 0.5, "suffix:px") var dot_size: float = 5.5

const ROAD_COLOR := Color(0.92, 0.94, 0.97)
const EDGE_COLOR := Color(0.04, 0.05, 0.07, 0.75)
## Empty space around the track, in pixels.
const MARGIN: float = 14.0
const POINTS: int = 160

var track: Track
var player: Car

var _outline: PackedVector2Array
var _scale: float = 1.0
var _middle: Vector2

## The dots are drawn on their own, so the track isn't redrawn all the time.
@onready var _dots: Control = $Dots


func _ready() -> void:
	_dots.draw.connect(_draw_dots)


func show_track(new_track: Track, new_player: Car) -> void:
	track = new_track
	player = new_player
	var flat := PackedVector2Array()
	for i in POINTS + 1:
		var spot := track.get_spot(track.get_lap_length() * i / POINTS, 0.0)
		flat.append(_seen_from_above(spot))
	var area := Rect2(flat[0], Vector2.ZERO)
	for point in flat:
		area = area.expand(point)
	var room := size - Vector2.ONE * MARGIN * 2.0
	_scale = minf(room.x / area.size.x, room.y / area.size.y)
	_middle = area.get_center()
	_outline.clear()
	for point in flat:
		_outline.append((point - _middle) * _scale + size / 2.0)
	queue_redraw()


func _process(_delta: float) -> void:
	if track != null:
		_dots.queue_redraw()


func _draw() -> void:
	if _outline.is_empty():
		return
	draw_polyline(_outline, EDGE_COLOR, road_thickness + 5.0, true)
	draw_polyline(_outline, ROAD_COLOR, road_thickness, true)
	# The start line.
	var left := _to_map(track.get_spot(track.start_line, -track.road_width))
	var right := _to_map(track.get_spot(track.start_line, track.road_width))
	var across := (right - left).normalized() * (road_thickness + 2.0)
	var line := (left + right) / 2.0
	draw_line(line - across, line + across, Color(0.9, 0.12, 0.1), 3.0, true)


func _draw_dots() -> void:
	if track == null:
		return
	for car: Car in get_tree().get_nodes_in_group("cars"):
		if car != player:
			_draw_dot(car, dot_size)
	# The player goes on top, and is bigger.
	_draw_dot(player, dot_size * 1.35)


func _draw_dot(car: Car, radius: float) -> void:
	var spot := _to_map(car.get_global_transform_interpolated().origin)
	var ring := Color.WHITE if car == player else Color(0.02, 0.02, 0.03)
	_dots.draw_circle(spot, radius + 2.0, ring, true, -1.0, true)
	_dots.draw_circle(spot, radius, car.map_color, true, -1.0, true)


func _to_map(spot: Vector3) -> Vector2:
	return (_seen_from_above(spot) - _middle) * _scale + size / 2.0


## Left is +X in this game, so X is flipped to keep left turns going left.
func _seen_from_above(spot: Vector3) -> Vector2:
	return Vector2(-spot.x, -spot.z)
