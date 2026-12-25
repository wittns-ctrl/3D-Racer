class_name TrackGrass
extends Node3D
## Grass blades beside the road of a big track. It feels where the ground is with rays, a
## few in each physics step, and plants the tufts there. The blades are the same as on the
## home circuit.

const MATERIAL: ShaderMaterial = preload("res://materials/track/grass_blades.tres")
## Length of one patch along the road, in metres.
const PATCH: float = 24.0
## Distance between the rays, along the road and away from it.
const GAP_ALONG: float = 3.0
const GAP_ASIDE: float = 1.5
## How many metres beside the road it grows.
const REACH: float = 13.5
## Tufts per square metre.
const DENSITY: float = 5.0
## Patches made in each step, so the game doesn't stop while the grass grows.
const PATCHES_PER_STEP: int = 3

var _track: Track
var _tuft: ArrayMesh
var _random := RandomNumberGenerator.new()
var _patches: Array[MultiMeshInstance3D] = []
var _amount: float = 1.0
var _view_distance: float = 60.0
var _next: int = 0


func _init(track: Track) -> void:
	_track = track
	name = "TrackGrass"
	_random.seed = 7
	_tuft = Track.make_tuft(_random)


func _physics_process(_delta: float) -> void:
	var count := int(_track.get_lap_length() / PATCH)
	for n in PATCHES_PER_STEP:
		if _next >= count * 2:
			set_physics_process(false)
			return
		_plant(floorf(_next / 2.0) * PATCH, -1.0 if _next % 2 == 0 else 1.0)
		_next += 1


## Shows only part of the grass, so the game runs faster on slower computers.
func set_quality(amount: float, view_distance: float) -> void:
	_amount = amount
	_view_distance = view_distance
	for patch in _patches:
		_apply_quality(patch)


func _apply_quality(patch: MultiMeshInstance3D) -> void:
	patch.multimesh.visible_instance_count = int(patch.multimesh.instance_count * _amount)
	patch.visibility_range_end = _view_distance + 20.0


func _plant(along: float, side: float) -> void:
	var rows := int(PATCH / GAP_ALONG) + 1
	var lines := int(REACH / GAP_ASIDE) + 1
	var spots: PackedVector3Array = []
	var grows: PackedByteArray = []
	var space := get_world_3d().direct_space_state
	for row in rows:
		for line in lines:
			var aside := side * (_track.road_width / 2.0 + line * GAP_ASIDE - 1.0)
			var spot := _track.get_spot(along + row * GAP_ALONG, aside)
			var ray := PhysicsRayQueryParameters3D.create(
					spot + Vector3.UP * (2.0 + line * 0.5), spot + Vector3.DOWN * 4.0, 1)
			var hit := space.intersect_ray(ray)
			var is_grass: bool = not hit.is_empty() \
					and (hit.collider as Node).is_in_group(ModelTrack.GRASS_GROUP) \
					and (hit.normal as Vector3).y > 0.6
			spots.append(hit.position if is_grass else spot)
			grows.append(1 if is_grass else 0)

	var origin := _track.get_spot(along + PATCH / 2.0, side * (_track.road_width + REACH) / 2.0)
	var data := PackedFloat32Array()
	for n in int(PATCH * REACH * DENSITY):
		var a := _random.randf() * (rows - 1)
		var b := _random.randf() * (lines - 1)
		var at := int(a) * lines + int(b)
		# All four corners around it must be grass, so none grows on the road.
		if grows[at] + grows[at + 1] + grows[at + lines] + grows[at + lines + 1] < 4:
			continue
		var near := spots[at].lerp(spots[at + 1], b - floorf(b))
		var far := spots[at + lines].lerp(spots[at + lines + 1], b - floorf(b))
		var local := near.lerp(far, a - floorf(a)) - origin
		var turn := _random.randf() * TAU
		var wide := _random.randf_range(0.9, 1.5)
		var c := cos(turn) * wide
		var s := sin(turn) * wide
		data.append_array([c, 0.0, s, local.x, 0.0, _random.randf_range(0.6, 1.3), 0.0, local.y,
				-s, 0.0, c, local.z])
	if data.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _tuft
	multimesh.instance_count = data.size() / 12
	multimesh.buffer = data
	var patch := MultiMeshInstance3D.new()
	patch.multimesh = multimesh
	patch.material_override = MATERIAL
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.position = origin
	add_child(patch)
	_patches.append(patch)
	_apply_quality(patch)
