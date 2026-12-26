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
## A probe takes a picture in about 9 drawn frames, and gets this many. The first picture is often
## broken and would turn everything round the probe black. So each probe takes two before
## anybody sees it. Only one probe works at a time, or they can spoil each other's pictures.
const PICTURE_FRAMES: int = 18
## Only the probes are on this layer, and only the helper camera sees it: ordinary cameras stop
## at layer 20.
const PROBE_LAYER: int = 1 << 20
const PICTURES: int = 2
const HELPER_DISTANCE: float = 5.0

## The places that still need a probe, and whether they have a roof.
var _spots: Array[float] = []
var _covered: Array[bool] = []
## The probe that is working, and how many frames it has had.
var _probe: ReflectionProbe
var _frames: int = 0
var _pictures: int = 0
var _last_drawn: int = 0
## A probe only works while a camera sees it. This one looks at each of them in turn.
var _helper := SubViewport.new()
var _helper_camera := Camera3D.new()


func _ready() -> void:
	_helper.size = Vector2i(16, 16)
	_helper.positional_shadow_atlas_size = 0
	_helper.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_helper_camera.cull_mask = PROBE_LAYER
	# With the real sky, two cameras in different places would make it redraw all the time.
	_helper_camera.environment = Environment.new()
	_helper.add_child(_helper_camera)
	add_child(_helper)
	# The roads can be measured only when the physics has started.
	set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_find_places()
	set_process(true)


func _process(_delta: float) -> void:
	var drawn := Engine.get_frames_drawn()
	if drawn == _last_drawn:
		return
	_last_drawn = drawn
	_frames += 1
	if _probe != null and _frames <= PICTURE_FRAMES:
		return
	_frames = 0
	if _probe != null:
		_pictures += 1
		if _pictures < PICTURES:
			# Any change of the probe makes it take a new picture.
			_probe.max_distance += 1.0
			return
		# From now on, everybody sees it.
		_probe.layers |= 1
	_pictures = 0
	if _spots.is_empty():
		_helper.queue_free()
		set_process(false)
	else:
		_probe = _add_probe(_spots.pop_front(), _covered.pop_front())


## From the start line on, so the first ones are ready before the race begins.
func _find_places() -> void:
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
		if _spots.size() >= most_probes:
			break
		if not covered[i]:
			until_skip -= 1.0
			if until_skip <= 0.0:
				until_skip += skip_every
				continue
		_spots.append(spots[i])
		_covered.append(covered[i])


func _add_probe(along: float, is_covered: bool) -> ReflectionProbe:
	var probe := ReflectionProbe.new()
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.interior = is_covered
	# Only reflections. The light from the sky stays the same everywhere.
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.size = Vector3(30.0, 14.0, tunnel_spacing + 14.0) if is_covered \
			else Vector3(70.0, 40.0, spacing * 1.15)
	probe.blend_distance = 5.0 if is_covered else 20.0
	probe.max_distance = 120.0 if is_covered else 300.0
	# Everything except the cars, which will have moved on.
	probe.cull_mask = 1
	probe.layers = PROBE_LAYER
	add_child(probe)
	var spot := track.get_spot(along, 0.0)
	var ahead := track.get_spot(along + 5.0, 0.0) - spot
	probe.global_position = spot + Vector3.UP * HEIGHT
	probe.global_rotation.y = atan2(ahead.x, ahead.z)
	_helper_camera.global_position = probe.global_position - ahead.normalized() * HELPER_DISTANCE
	_helper_camera.look_at(probe.global_position)
	return probe


func _has_roof(along: float) -> bool:
	var from := track.get_spot(along, 0.0) + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * ROOF_HEIGHT)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
