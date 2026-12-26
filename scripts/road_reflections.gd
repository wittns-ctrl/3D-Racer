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
## A probe takes a picture in about 9 drawn frames, and gets this many. Only one probe works at a
## time.
const PICTURE_FRAMES: int = 18
## While the graphics chip is still preparing its programs, a picture can be broken, and then
## everything round the probe turns black. So nobody sees a probe before its picture is checked.
## A broken one is taken again later, this many times. After that, the road reflects the sky.
const MOST_TRIES: int = 12
## Only the probes and the test balls are on this layer, and only the helper camera sees it:
## ordinary cameras stop at layer 20.
const HELPER_LAYER: int = 1 << 20
const HELPER_DISTANCE: float = 5.0
const HELPER_SIZE: int = 16
## The test balls shine this much by themselves. If one is darker, it reflects a broken picture.
const BALL_GLOW: float = 0.3
## A broken picture can also be bright green. In a good one, the weakest of red, green and blue
## is at least this share of the strongest.
const LEAST_COLOR: float = 0.35


## A place for a probe.
class Place:
	var along: float
	var is_covered: bool
	var probe: ReflectionProbe
	var tries: int = 0


## The places without a good picture. The first one is being worked on.
var _places: Array[Place] = []
var _frames: int = 0
var _last_drawn: int = 0
## A probe only works while a camera sees it. This one looks at each of them in turn.
var _helper := SubViewport.new()
var _helper_camera := Camera3D.new()


func _ready() -> void:
	_make_helper()
	# The roads can be measured only when the physics has started.
	set_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_find_places()
	_start_picture()
	set_process(true)


func _process(_delta: float) -> void:
	var drawn := Engine.get_frames_drawn()
	if drawn == _last_drawn:
		return
	_last_drawn = drawn
	_frames += 1
	if _frames <= PICTURE_FRAMES:
		return
	var place: Place = _places.pop_front()
	if _is_picture_good():
		# From now on, everybody sees it.
		place.probe.layers = 1
	else:
		place.probe.layers = 0
		if place.tries < MOST_TRIES:
			_places.append(place)
	if _places.is_empty():
		_helper.queue_free()
		set_process(false)
	else:
		_start_picture()


func _start_picture() -> void:
	_frames = 0
	var place := _places[0]
	place.tries += 1
	if place.probe == null:
		place.probe = _add_probe(place.along, place.is_covered)
	else:
		# Any change of the probe makes it take a new picture.
		place.probe.max_distance += 1.0
	place.probe.layers = HELPER_LAYER
	_helper_camera.global_transform = place.probe.global_transform.translated_local(
			Vector3.BACK * HELPER_DISTANCE)


## The balls stay in front of the helper camera, and reflect the probe it looks at.
func _is_picture_good() -> bool:
	var picture := _helper.get_texture().get_image()
	for x in range(1, HELPER_SIZE, 2):
		var color := picture.get_pixel(x, HELPER_SIZE / 2)
		var brightest := maxf(color.r, maxf(color.g, color.b))
		if color.get_luminance() < BALL_GLOW * 0.5 \
				or minf(color.r, minf(color.g, color.b)) < brightest * LEAST_COLOR:
			return false
	return true


func _make_helper() -> void:
	_helper.size = Vector2i.ONE * HELPER_SIZE
	_helper.positional_shadow_atlas_size = 0
	_helper.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_helper_camera.cull_mask = HELPER_LAYER
	# With the real sky, two cameras in different places would make it redraw all the time.
	_helper_camera.environment = Environment.new()
	_helper.add_child(_helper_camera)
	add_child(_helper)
	# One ball for matt things such as trees, and one for shiny ones such as cars.
	for side: float in [-1.0, 1.0]:
		var material := StandardMaterial3D.new()
		material.metallic = 1.0
		material.roughness = 1.0 if side < 0.0 else 0.3
		material.emission_enabled = true
		material.emission = Color.WHITE
		material.emission_energy_multiplier = BALL_GLOW
		var ball := MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		ball.material_override = material
		ball.layers = HELPER_LAYER
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.position = Vector3(side * 0.5, 0.0, -0.75)
		_helper_camera.add_child(ball)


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
		if _places.size() >= most_probes:
			break
		if not covered[i]:
			until_skip -= 1.0
			if until_skip <= 0.0:
				until_skip += skip_every
				continue
		var place := Place.new()
		place.along = spots[i]
		place.is_covered = covered[i]
		_places.append(place)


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
	# For everything, and for the test balls.
	probe.reflection_mask = 0xFFFFF | HELPER_LAYER
	add_child(probe)
	var spot := track.get_spot(along, 0.0)
	var ahead := track.get_spot(along + 5.0, 0.0) - spot
	probe.global_position = spot + Vector3.UP * HEIGHT
	probe.global_rotation.y = atan2(ahead.x, ahead.z)
	return probe


func _has_roof(along: float) -> bool:
	var from := track.get_spot(along, 0.0) + Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * ROOF_HEIGHT)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
