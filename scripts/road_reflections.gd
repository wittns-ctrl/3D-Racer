class_name RoadReflections
extends Node3D
## Puts reflection probes along the track, so cars and puddles reflect the buildings
## and tunnel walls round them instead of only the sky. Each probe takes its picture
## once, so it costs almost nothing while you drive.

@export var track: Track
## Distance between probes in the open.
@export_range(40.0, 1000.0, 10.0, "suffix:m") var spacing: float = 200.0
## Distance between probes in tunnels and under bridges.
@export_range(10.0, 100.0, 5.0, "suffix:m") var tunnel_spacing: float = 40.0
## Never more than this many. The project's reflection atlas has room for 32.
@export_range(1, 32, 1) var most_probes: int = 28

const HEIGHT: float = 2.5
const ROOF_HEIGHT: float = 14.0
## A probe takes its picture in about 9 drawn frames, and only one probe at a time does so.
## It is switched on after this many frames of its own. Too early, and it would show random
## colours or turn everything round it black, and that can last.
const PICTURE_FRAMES: float = 18.0
## Every kind of object uses the probe's reflections.
const EVERYTHING: int = 0xFFFFF

## Probes that aren't ready, and how many frames they have had.
var _waiting: Dictionary[ReflectionProbe, float] = {}
var _last_drawn: int = 0


func _ready() -> void:
	# The roads can be measured only when the physics has started.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_place_probes()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var drawn := Engine.get_frames_drawn()
	if camera == null or drawn == _last_drawn or _waiting.is_empty():
		return
	_last_drawn = drawn
	# A probe that isn't in view doesn't work on its picture. Every probe that may be in view
	# can take a turn, even if only a corner of its box is visible.
	var planes := camera.get_frustum()
	var sharing := 0
	for probe: ReflectionProbe in _waiting:
		var reach := probe.size.length() / 2.0
		if planes.all(func(plane: Plane) -> bool: return plane.distance_to(probe.global_position) < reach):
			sharing += 1
	for probe: ReflectionProbe in _waiting.keys():
		if camera.is_position_in_frustum(probe.global_position):
			_waiting[probe] += 1.0 / sharing
			if _waiting[probe] > PICTURE_FRAMES:
				probe.reflection_mask = EVERYTHING
				_waiting.erase(probe)


func _place_probes() -> void:
	var length := track.get_lap_length()
	var spots: Array[float] = []
	var covered: Array[bool] = []
	var along := 0.0
	var last := -INF
	while along < length:
		var is_covered := _has_roof(along)
		if along - last >= (tunnel_spacing if is_covered else spacing):
			spots.append(along)
			covered.append(is_covered)
			last = along
		along += 10.0
	# On a long track, leave out some of the open places, but never a tunnel.
	var open := covered.count(false)
	var too_many := maxi(spots.size() - most_probes, 0)
	var skip_every := float(open) / too_many if too_many > 0 else INF
	var until_skip := skip_every
	for i in spots.size():
		if get_child_count() >= most_probes:
			break
		if not covered[i]:
			until_skip -= 1.0
			if until_skip <= 0.0:
				until_skip += skip_every
				continue
		_add_probe(spots[i], covered[i])


func _add_probe(along: float, is_covered: bool) -> void:
	var probe := ReflectionProbe.new()
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.interior = is_covered
	# Only reflections. The light from the sky stays the same everywhere.
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.reflection_mask = 0
	probe.size = Vector3(30.0, 14.0, tunnel_spacing + 14.0) if is_covered \
			else Vector3(70.0, 40.0, spacing * 1.15)
	probe.blend_distance = 5.0 if is_covered else 20.0
	probe.max_distance = 120.0 if is_covered else 300.0
	# Everything except the cars, which will have moved on.
	probe.cull_mask = 1
	add_child(probe)
	var spot := track.get_spot(along, 0.0)
	var ahead := track.get_spot(along + 5.0, 0.0) - spot
	probe.global_position = spot + Vector3.UP * HEIGHT
	probe.global_rotation.y = atan2(ahead.x, ahead.z)
	_waiting[probe] = 0.0


func _has_roof(along: float) -> bool:
	var from := track.get_spot(along, 0.0) + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * ROOF_HEIGHT)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
