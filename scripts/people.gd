class_name People
extends Node3D
## The spectators and walkers beside the road. Groups of people close together are drawn at
## once, with simpler models further away. They have no collision: they only stand where
## something solid is between them and the road.

const MODELS: PackedScene = preload("res://assets/people/people.glb")
const SHADER: Shader = preload("res://shaders/people.gdshader")
const KINDS: Array[String] = ["Man", "Fan", "Woman", "Girl", "Elder"]
## Up to how far away each level of detail is used, in metres.
const NEAR: float = 16.0
const MIDDLE: float = 42.0
## Size of the groups.
const CELL: float = 28.0
## People blend in with the crowd: these shares of them stand still, clap, cheer and so on.
const STANDING_MOVES: Array[int] = [
	PeoplePoses.Move.IDLE, PeoplePoses.Move.IDLE, PeoplePoses.Move.IDLE, PeoplePoses.Move.CLAP,
	PeoplePoses.Move.CLAP, PeoplePoses.Move.CHEER, PeoplePoses.Move.WAVE, PeoplePoses.Move.PHONE,
]
const SITTING_MOVES: Array[int] = [
	PeoplePoses.Move.SIT, PeoplePoses.Move.SIT, PeoplePoses.Move.SIT_CLAP,
]
const WALKING_SPEED: float = 1.35

static var _meshes: Array[Array] = []

## The share of people that is shown, and how far away.
var _amount: float = 1.0
var _far: float = 220.0
## Whether people further than NEAR have a shadow.
var _far_shadows: bool = false
var _groups: Array[MultiMeshInstance3D] = []
var _material := ShaderMaterial.new()
var _random := RandomNumberGenerator.new()
var _walkers: Array[Walker] = []
## For the walkers: one drawing for each kind of person, close by and further away.
var _walk_groups: Array[Array] = []


class Walker:
	var path: PackedVector3Array
	var length: float
	var place: float
	var speed: float
	var kind: int
	var size: float
	var side: float
	var custom: Color


func _init() -> void:
	name = "People"
	_random.seed = 11
	_material.shader = SHADER
	_material.set_shader_parameter("poses", PeoplePoses.get_picture())
	if _meshes.is_empty():
		var scene := MODELS.instantiate()
		for kind in KINDS:
			var levels: Array[Mesh] = []
			for level in 3:
				levels.append((scene.find_child("%s_%d" % [kind, level], true, false) as MeshInstance3D).mesh)
			_meshes.append(levels)
		scene.free()


func _ready() -> void:
	add_to_group("people")


## Adds everybody in this plan.
func add_plan(plan: CrowdPlan) -> void:
	_add_crowd(plan.standing, STANDING_MOVES)
	_add_crowd(plan.sitting, SITTING_MOVES)
	for path in plan.walks:
		_add_walkers(path)
	_make_walk_groups()


## Shows fewer people, and less far away, on slower computers.
func set_quality(amount: float, far: float, far_shadows: bool) -> void:
	_amount = amount
	_far_shadows = far_shadows
	_far = far
	for group in _groups:
		_apply_quality(group)


func _apply_quality(group: MultiMeshInstance3D) -> void:
	group.multimesh.visible_instance_count = ceili(group.multimesh.instance_count * _amount)
	match group.get_meta("level"):
		1:
			group.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _far_shadows
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		2:
			group.visibility_range_end = _far


func _add_crowd(places: PackedVector4Array, moves: Array[int]) -> void:
	# Sorted by group and by kind of person, because each drawing has one model.
	var cells: Dictionary[Vector4i, Array] = {}
	for place in places:
		var kind := _random.randi() % KINDS.size()
		var cell := Vector4i(floori(place.x / CELL), floori(place.y / 12.0), floori(place.z / CELL), kind)
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(place)
	for cell in cells:
		var group: Array = cells[cell]
		# Mixed, so hiding the last ones thins the crowd evenly.
		for i in range(group.size() - 1, 0, -1):
			var other := _random.randi_range(0, i)
			var kept: Vector4 = group[i]
			group[i] = group[other]
			group[other] = kept
		var middle := Vector3.ZERO
		for place: Vector4 in group:
			middle += Vector3(place.x, place.y, place.z) / group.size()
		var transforms: Array[Transform3D] = []
		var customs: Array[Color] = []
		for place: Vector4 in group:
			var size := _get_size(cell.w)
			var turn := Basis(Vector3.UP, place.w + _random.randfn(0.0, 0.12)).scaled(Vector3.ONE * size)
			transforms.append(Transform3D(turn, Vector3(place.x, place.y, place.z) - middle))
			customs.append(_make_custom(moves[_random.randi() % moves.size()]))
		_add_group(cell.w, 0, 0.0, NEAR, middle, transforms, customs)
		_add_group(cell.w, 1, NEAR, MIDDLE, middle, transforms, customs)
		_add_group(cell.w, 2, MIDDLE, _far, middle, transforms, customs)


func _get_size(kind: int) -> float:
	var usual: float = [1.0, 1.02, 0.95, 0.93, 0.98][kind]
	# Some of the last kind of woman are children.
	if kind == 3 and _random.randf() < 0.35:
		return _random.randf_range(0.68, 0.82)
	return usual * _random.randf_range(0.95, 1.05)


## Movement, start of the movement, look and speed. See people.gdshader.
func _make_custom(move: int) -> Color:
	return Color(move, _random.randf(), _random.randf(), _random.randf_range(0.85, 1.15))


func _add_group(kind: int, level: int, from: float, to: float, middle: Vector3,
		transforms: Array[Transform3D], customs: Array[Color]) -> void:
	var group := _make_drawing(kind, level, transforms.size())
	for i in transforms.size():
		group.multimesh.set_instance_transform(i, transforms[i])
		group.multimesh.set_instance_custom_data(i, customs[i])
	group.position = middle
	group.visibility_range_begin = from
	group.visibility_range_end = to
	group.set_meta("level", level)
	add_child(group)
	_groups.append(group)
	_apply_quality(group)


func _make_drawing(kind: int, level: int, count: int) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _meshes[kind][level]
	multimesh.instance_count = count
	var drawing := MultiMeshInstance3D.new()
	drawing.multimesh = multimesh
	drawing.material_override = _material
	# The model moves in the shader, up to raised arms.
	drawing.extra_cull_margin = 0.6
	if level == 2:
		drawing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return drawing


func _add_walkers(path: PackedVector3Array) -> void:
	var length := 0.0
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	for n in maxi(roundi(length / 14.0), 1):
		var walker := Walker.new()
		walker.path = path
		walker.length = length
		walker.place = _random.randf() * length * 2.0
		walker.kind = _random.randi() % KINDS.size()
		walker.size = _get_size(walker.kind)
		walker.speed = WALKING_SPEED * walker.size * _random.randf_range(0.85, 1.15)
		walker.side = _random.randf_range(0.25, 0.75)
		walker.custom = _make_custom(PeoplePoses.Move.WALK)
		# The steps fit the speed, so the feet don't slide.
		walker.custom.a = walker.speed / walker.size / 1.33
		_walkers.append(walker)


func _make_walk_groups() -> void:
	set_process(not _walkers.is_empty())
	for kind in KINDS.size():
		var both: Array[MultiMeshInstance3D] = []
		for level in 2:
			var drawing := _make_drawing(kind, level, _walkers.size())
			drawing.multimesh.visible_instance_count = 0
			# They move in every frame, so they are smooth already.
			drawing.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			drawing.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
			add_child(drawing)
			both.append(drawing)
		_walk_groups.append(both)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var counts: Array[int] = []
	counts.resize(KINDS.size() * 2)
	for i in _walkers.size():
		var walker := _walkers[i]
		walker.place = fposmod(walker.place + walker.speed * delta, walker.length * 2.0)
		if i > _walkers.size() * _amount:
			continue
		var spot := _find_place(walker)
		var far := spot.origin.distance_to(eye)
		if far > 150.0:
			continue
		var level := 0 if far < NEAR else 1
		var multimesh := (_walk_groups[walker.kind][level] as MultiMeshInstance3D).multimesh
		var at := walker.kind * 2 + level
		multimesh.set_instance_transform(counts[at], spot)
		multimesh.set_instance_custom_data(counts[at], walker.custom)
		counts[at] += 1
	for kind in KINDS.size():
		for level in 2:
			(_walk_groups[kind][level] as MultiMeshInstance3D).multimesh.visible_instance_count = \
					counts[kind * 2 + level]


## The way there on one side of the pavement, and back on the other.
func _find_place(walker: Walker) -> Transform3D:
	var goes_back := walker.place > walker.length
	var left := walker.length * 2.0 - walker.place if goes_back else walker.place
	var path := walker.path
	var i := 0
	while i < path.size() - 2 and left > path[i].distance_to(path[i + 1]):
		left -= path[i].distance_to(path[i + 1])
		i += 1
	var long := maxf(path[i].distance_to(path[i + 1]), 0.01)
	var spot := path[i].lerp(path[i + 1], clampf(left / long, 0.0, 1.0))
	var way := (path[i + 1] - path[i]) / long * (-1.0 if goes_back else 1.0)
	spot += way.cross(Vector3.UP).normalized() * walker.side
	var turn := Basis(Vector3.UP, atan2(way.x, way.z)).scaled(Vector3.ONE * walker.size)
	return Transform3D(turn, spot)
