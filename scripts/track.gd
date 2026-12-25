@tool
class_name Track
extends Path3D
## Builds a road along this path: asphalt, curbs, barriers and grass.
## To change the route, select this node in the editor and drag its points.
## The road rebuilds itself. The path must stay flat and end where it starts.

@export_group("Road")
## Width of the asphalt.
@export_range(4.0, 20.0, 0.5, "suffix:m") var road_width: float = 10.0
@export var road_material: ShaderMaterial
## Where the start line is, measured along the path from its first point.
@export_range(0.0, 200.0, 1.0, "suffix:m") var start_line: float = 40.0

@export_group("Speed")
## Cars reach this many times their usual top speed here. For long tracks.
@export_range(1.0, 2.5, 0.05) var speed_boost: float = 1.0
## Sideways grip the opponents trust in corners here. 0 = their own setting.
@export_range(0.0, 30.0, 0.5, "suffix:m/s²") var rival_corner_grip: float = 0.0
## How hard the opponents expect to brake here. 0 = their own setting.
@export_range(0.0, 15.0, 0.5, "suffix:m/s²") var rival_braking: float = 0.0
## Cars that fall below this height are put back on the road.
@export var fall_limit: float = -10.0

@export_group("Curbs")
@export_range(0.2, 2.0, 0.1, "suffix:m") var curb_width: float = 1.0
@export_range(0.0, 0.15, 0.01, "suffix:m") var curb_height: float = 0.05
## Corners tighter than this radius get curbs.
@export_range(10.0, 200.0, 1.0, "suffix:m") var curb_radius: float = 75.0
@export var curb_material: Material

@export_group("Barriers")
## Gap between the edge of the road and the barrier.
@export_range(1.0, 20.0, 0.5, "suffix:m") var barrier_gap: float = 4.0
@export var barrier_material: Material

@export_group("Street lamps")
## Distance between lamps. They stand on both sides in turn. 0 = no lamps.
@export_range(0.0, 200.0, 5.0, "suffix:m") var lamp_spacing: float = 45.0
@export_range(3.0, 15.0, 0.5, "suffix:m") var lamp_height: float = 8.0
@export var lamp_post_material: Material
@export var lamp_light_material: Material

@export_group("Grass")
## Grass tufts per square metre. Lower this if the game runs slowly.
@export_range(0.0, 20.0, 0.5) var grass_density: float = 8.0
## How far from the edge of the road grass grows.
@export_range(1.0, 40.0, 1.0, "suffix:m") var grass_reach: float = 16.0
@export var grass_material: ShaderMaterial

const POST_SPACING: int = 2
const GRASS_CHUNK: int = 12
const GRASS_CELL: float = 0.5
## Cross-section of a metal guard rail: (towards the road, height).
const RAIL_PROFILE: Array[Vector2] = [
	Vector2(0.00, 0.42), Vector2(0.08, 0.47), Vector2(0.08, 0.53), Vector2(0.01, 0.58),
	Vector2(0.08, 0.63), Vector2(0.08, 0.69), Vector2(0.00, 0.74),
]

var _points: PackedVector3Array
var _rights: PackedVector3Array
## How tightly the road turns at each slice. Positive = left, 1 / radius.
var _bends: PackedFloat32Array
## Curb size from 0 to 1 at each slice, for the left and right side.
var _curbs_left: PackedFloat32Array
var _curbs_right: PackedFloat32Array
var _slice_length: float
var _generated: Node3D
var _grass: Array[MultiMeshInstance3D] = []
## Pavements without grass: from and to along the track, and their two sides.
var paths: Array[Vector2] = []
var path_edges := Vector2.ZERO
var _grass_amount: float = 1.0
## Grass further away than this is hidden. Set by the graphics quality.
var _grass_view_distance: float = 60.0
var _rebuild_queued: bool = false
var _racing_line: RacingLine


func _ready() -> void:
	add_to_group("tracks")
	build()
	if Engine.is_editor_hint():
		curve_changed.connect(_queue_rebuild)


## Length of one lap in metres.
func get_lap_length() -> float:
	return curve.get_baked_length()


## How far along the path a place is, in metres from its first point.
func get_along(spot: Vector3) -> float:
	return curve.get_closest_offset(to_local(spot))


## How far a place is from the middle of the road. Positive = right.
func get_side_offset(spot: Vector3, along: float) -> float:
	var slice := int(along / _slice_length) % _points.size()
	return (to_local(spot) - _points[slice]).dot(_rights[slice])


## The place this far along the path, and this far right of the middle.
func get_spot(along: float, side_offset: float) -> Vector3:
	var place := fposmod(along / _slice_length, _points.size())
	var slice := int(place) % _points.size()
	var here := _beside(slice, side_offset, 0.0)
	return to_global(here.lerp(_beside(slice + 1, side_offset, 0.0), place - floorf(place)))


## Where a car starts. Place 0 is the front of the grid.
func get_grid_place(place: int) -> Transform3D:
	if _points.is_empty():
		_measure()
	var along := fposmod((start_line - 4.0 - 6.0 * place) / _slice_length, _points.size())
	var slice := int(along)
	var side := -2.5 if place % 2 == 0 else 2.5
	var forward := _rights[slice].cross(Vector3.DOWN)
	var spot := _beside(slice, side, _get_grid_height()).lerp(
			_beside(slice + 1, side, _get_grid_height()), along - slice)
	return Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.z)), spot)


## How tightly the middle of the road turns here (1 / radius). Positive = left.
func get_signed_bend(along: float) -> float:
	return _bends[int(fposmod(along / _slice_length, _bends.size())) % _bends.size()]


func get_bend(along: float) -> float:
	return absf(get_signed_bend(along))


## The best way round, for opponents to follow. Worked out once, when first used.
func get_racing_line() -> RacingLine:
	if _racing_line == null:
		_racing_line = RacingLine.new(_points, _rights, _slice_length, road_width / 2.0 - 1.4)
	return _racing_line


## True if this wheel is on the asphalt or the curbs.
func is_wheel_on_road(wheel: CarWheel) -> bool:
	return wheel.surface != CarWheel.Surface.DIRT and wheel.surface != CarWheel.Surface.AIR


## What a wheel stands on.
func get_surface(wheel: CarWheel) -> CarWheel.Surface:
	var spot := wheel.get_contact_point()
	var along := get_along(spot)
	var offset := get_side_offset(spot, along)
	if not _is_between_edges(along, offset):
		return CarWheel.Surface.DIRT
	if absf(offset) > road_width / 2.0:
		return CarWheel.Surface.KERB
	var wetness: float = road_material.get_shader_parameter("wetness") if road_material != null \
			and road_material.get_shader_parameter("wetness") != null else Puddles.USUAL_WETNESS
	return CarWheel.Surface.WET if Puddles.is_water(spot, wetness) else CarWheel.Surface.ASPHALT


## True on the asphalt and the curbs, false on the grass.
func is_on_road(spot: Vector3) -> bool:
	var along := get_along(spot)
	return _is_between_edges(along, get_side_offset(spot, along))


func _is_between_edges(along: float, offset: float) -> bool:
	var slice := int(along / _slice_length) % _points.size()
	var curb := _curbs_left[slice] if offset < 0.0 else _curbs_right[slice]
	return absf(offset) <= road_width / 2.0 + curb_width * curb


## Shows only part of the grass, so the game runs faster on slower computers.
func set_grass_quality(amount: float, view_distance: float) -> void:
	_grass_amount = clampf(amount, 0.0, 1.0)
	_grass_view_distance = view_distance
	if grass_material != null:
		grass_material.set_shader_parameter("fade_start", view_distance * 0.5)
		grass_material.set_shader_parameter("fade_end", view_distance)
	for patch in _grass:
		patch.multimesh.visible_instance_count = int(patch.multimesh.instance_count * _grass_amount)
		# The limit is measured from the middle of a patch, so allow for its size.
		patch.visibility_range_end = view_distance + 20.0


func build() -> void:
	_grass.clear()
	_racing_line = null
	if _generated != null:
		_generated.free()
	_generated = Node3D.new()
	_generated.name = "Generated"
	add_child(_generated)
	if curve == null or curve.get_baked_length() < 50.0:
		return
	_measure()
	_build_road()
	_build_curbs()
	_build_barriers()
	_build_lamps()
	_build_grass()
	_generated.add_child(RubberLine.make(self))


## Waits a moment, so dragging a point doesn't rebuild on every tiny move.
func _queue_rebuild() -> void:
	if _rebuild_queued:
		return
	_rebuild_queued = true
	await get_tree().create_timer(0.4).timeout
	_rebuild_queued = false
	build()


## Cars on the grid start this high above the route, and settle on the road.
func _get_grid_height() -> float:
	return 0.05


## Distance between road slices.
func _get_step() -> float:
	return 2.0


func _measure() -> void:
	var length := curve.get_baked_length()
	var count := int(length / _get_step())
	_slice_length = length / count
	_points.resize(count)
	_rights.resize(count)
	_bends.resize(count)
	for i in count:
		_points[i] = curve.sample_baked(i * _slice_length, true)
	for i in count:
		var forward := (_points[(i + 1) % count] - _points[i - 1]).normalized()
		_rights[i] = forward.cross(Vector3.UP).normalized()
	for i in count:
		var before := _rights[i - 1]
		var after := _rights[(i + 1) % count]
		_bends[i] = before.signed_angle_to(after, Vector3.UP) / (2.0 * _slice_length)
	_curbs_left = _get_curb_sizes(1.0)
	_curbs_right = _get_curb_sizes(-1.0)


## Curbs go on the inside of a corner, and taper off at both ends.
func _get_curb_sizes(turn_direction: float) -> PackedFloat32Array:
	var count := _points.size()
	var sizes := PackedFloat32Array()
	sizes.resize(count)
	for i in count:
		sizes[i] = 1.0 if _bends[i] * turn_direction > 1.0 / curb_radius else 0.0
	for pass_number in 3:
		var smooth := sizes.duplicate()
		for i in count:
			smooth[i] = (sizes[i - 1] + sizes[i] + sizes[(i + 1) % count]) / 3.0
		sizes = smooth
	return sizes


## A point beside the road. Positive offset is to the right.
func _beside(slice: int, offset: float, height: float) -> Vector3:
	var i := slice % _points.size()
	return _points[i] + _rights[i] * offset + Vector3.UP * height


func _build_road() -> void:
	var half := road_width / 2.0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _points.size():
		_add_quad(tool, i, Vector2(-half, 0.0), Vector2(half, 0.0),
				Vector2(-half, 0.0), Vector2(half, 0.0))
	tool.generate_normals()
	_add_mesh("Road", tool.commit(), road_material)
	if road_material != null:
		road_material.set_shader_parameter("half_width", half)
		road_material.set_shader_parameter("start_line", start_line)
		# Fit a whole number of dashes into the lap, so there is no odd one.
		var length := curve.get_baked_length()
		road_material.set_shader_parameter("dash_spacing", length / roundf(length / 9.0))


func _build_curbs() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := road_width / 2.0
	var count := _points.size()
	for i in count:
		for side: float in [-1.0, 1.0]:
			var sizes := _curbs_left if side < 0.0 else _curbs_right
			var a := sizes[i]
			var b := sizes[(i + 1) % count]
			if a <= 0.0 and b <= 0.0:
				continue
			# Slopes up from the road, then drops to the grass.
			var profile: Array[Vector2] = [
				Vector2(0.0, 0.0), Vector2(0.75, 1.0), Vector2(0.9, 1.0), Vector2(1.0, -0.8)]
			for p in profile.size() - 1:
				var size := Vector2(curb_width * side, curb_height)
				var inner_a := Vector2(half * side, 0.002) + profile[p] * size * a
				var outer_a := Vector2(half * side, 0.002) + profile[p + 1] * size * a
				var inner_b := Vector2(half * side, 0.002) + profile[p] * size * b
				var outer_b := Vector2(half * side, 0.002) + profile[p + 1] * size * b
				if side < 0.0:
					_add_quad(tool, i, outer_a, inner_a, outer_b, inner_b)
				else:
					_add_quad(tool, i, inner_a, outer_a, inner_b, outer_b)
	tool.generate_normals()
	var mesh := tool.commit()
	if mesh.get_surface_count() == 0:
		return
	_add_mesh("Curbs", mesh, curb_material)

	var body := StaticBody3D.new()
	body.name = "CurbCollision"
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	_generated.add_child(body)


func _build_barriers() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.name = "BarrierCollision"
	var bounce := PhysicsMaterial.new()
	bounce.friction = 0.2
	body.physics_material_override = bounce
	var distance := road_width / 2.0 + barrier_gap

	for side: float in [-1.0, 1.0]:
		for i in _points.size():
			for p in RAIL_PROFILE.size() - 1:
				var low := Vector2(side * (distance - RAIL_PROFILE[p].x), RAIL_PROFILE[p].y)
				var high := Vector2(side * (distance - RAIL_PROFILE[p + 1].x), RAIL_PROFILE[p + 1].y)
				if side < 0.0:
					_add_quad(tool, i, low, high, low, high)
				else:
					_add_quad(tool, i, high, low, high, low)

			var here := _beside(i, side * distance, 0.0)
			var next := _beside(i + 1, side * distance, 0.0)
			var facing := Basis.looking_at(next - here, Vector3.UP)
			if i % POST_SPACING == 0:
				posts.append(Transform3D(facing, _beside(i, side * (distance + 0.08), 0.35)))

			# A thick, simple box is more reliable to hit than the thin rail.
			var box := BoxShape3D.new()
			box.size = Vector3(1.0, 1.2, here.distance_to(next) + 0.1)
			var collision := CollisionShape3D.new()
			collision.shape = box
			var middle := (here + next) / 2.0 + _rights[i] * side * 0.42 + Vector3.UP * 0.6
			collision.transform = Transform3D(facing, middle)
			body.add_child(collision)

	tool.generate_normals()
	_add_mesh("Rails", tool.commit(), barrier_material)
	_generated.add_child(body)

	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.1, 0.8, 0.12)
	post_mesh.material = barrier_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = post_mesh
	multimesh.instance_count = posts.size()
	for i in posts.size():
		multimesh.set_instance_transform(i, posts[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Posts"
	instance.multimesh = multimesh
	_generated.add_child(instance)


## Lamps behind the barriers, leaning over the road.
func _build_lamps() -> void:
	if lamp_spacing <= 0.0:
		return
	var places: Array[Transform3D] = []
	var distance := road_width / 2.0 + barrier_gap + 1.0
	var pairs := maxi(roundi(curve.get_baked_length() / lamp_spacing / 2.0), 1)
	for n in pairs * 2:
		var slice := int(n * _points.size() / float(pairs * 2))
		var side := -1.0 if n % 2 == 0 else 1.0
		var spot := _beside(slice, side * distance, 0.0)
		if _is_near_road(spot, distance - 0.5):
			# Another part of the track passes here.
			continue
		# The arm points along -X, towards the road.
		var arm := _rights[slice] * side
		places.append(Transform3D(Basis(arm, Vector3.UP, arm.cross(Vector3.UP)), spot))

	var post := CylinderMesh.new()
	post.top_radius = 0.06
	post.bottom_radius = 0.11
	post.height = lamp_height
	post.radial_segments = 8
	post.rings = 1
	_add_copies("LampPosts", post, lamp_post_material, places, Vector3(0.0, lamp_height / 2.0, 0.0))
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(2.4, 0.08, 0.08)
	_add_copies("LampArms", arm_mesh, lamp_post_material, places, Vector3(-1.15, lamp_height, 0.0))
	var head := BoxMesh.new()
	head.size = Vector3(0.75, 0.12, 0.28)
	_add_copies("LampHeads", head, lamp_post_material, places, Vector3(-2.4, lamp_height + 0.02, 0.0))
	var light := BoxMesh.new()
	light.size = Vector3(0.62, 0.04, 0.2)
	_add_copies("LampLights", light, lamp_light_material, places, Vector3(-2.4, lamp_height - 0.055, 0.0))


func _is_near_road(spot: Vector3, room: float) -> bool:
	for point in _points:
		if point.distance_to(spot) < room:
			return true
	return false


func _add_copies(copies_name: String, mesh: PrimitiveMesh, material: Material,
		places: Array[Transform3D], offset: Vector3) -> void:
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = places.size()
	for i in places.size():
		multimesh.set_instance_transform(i, places[i].translated_local(offset))
	var instance := MultiMeshInstance3D.new()
	instance.name = copies_name
	instance.multimesh = multimesh
	_generated.add_child(instance)


func _build_grass() -> void:
	if grass_density <= 0.0:
		return
	var half := road_width / 2.0
	var count := _points.size()
	var random := RandomNumberGenerator.new()
	random.seed = 7

	# Remember where the road is, so no grass grows on another part of it.
	var road_cells: Dictionary[Vector2i, bool] = {}
	for i in count:
		for forward in 4:
			var centre := _points[i].lerp(_points[(i + 1) % count], forward / 4.0)
			var offset := -half - curb_width * _curbs_left[i]
			while offset < half + curb_width * _curbs_right[i]:
				road_cells[_get_cell(centre + _rights[i] * offset)] = true
				offset += GRASS_CELL * 0.8

	var tuft := make_tuft(random)
	var per_slice := int(grass_density * _slice_length * grass_reach)
	for first in range(0, count, GRASS_CHUNK):
		for side: float in [-1.0, 1.0]:
			var sizes := _curbs_left if side < 0.0 else _curbs_right
			var origin := _beside(first + GRASS_CHUNK / 2, side * (half + grass_reach / 2.0), -0.03)
			var data := PackedFloat32Array()
			# Go round all slices again and again, so hiding the last tufts thins the
			# grass evenly instead of leaving gaps.
			for n in per_slice:
				for i in range(first, mini(first + GRASS_CHUNK, count)):
					var offset := half + 0.15 + curb_width * sizes[i] + random.randf() * grass_reach
					var spot := _beside(i, side * offset, -0.03)
					spot += _rights[i].cross(Vector3.UP) * (random.randf() - 0.5) * _slice_length
					if road_cells.has(_get_cell(spot)) or _is_on_path(i * _slice_length, side * offset):
						continue
					var turn := random.randf() * TAU
					var wide := random.randf_range(0.8, 1.3)
					var tall := random.randf_range(0.6, 1.3)
					var c := cos(turn) * wide
					var s := sin(turn) * wide
					var local := spot - origin
					data.append_array([c, 0.0, s, local.x, 0.0, tall, 0.0, local.y, -s, 0.0, c, local.z])
			if data.is_empty():
				continue
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.mesh = tuft
			multimesh.instance_count = data.size() / 12
			multimesh.buffer = data
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = multimesh
			instance.material_override = grass_material
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.position = origin
			_generated.add_child(instance)
			_grass.append(instance)
	set_grass_quality(_grass_amount, _grass_view_distance)


## True on a pavement. HomeScenery sets where those are.
func _is_on_path(along: float, offset: float) -> bool:
	if offset < path_edges.x or offset > path_edges.y:
		return false
	return paths.any(func(path: Vector2) -> bool: return along > path.x and along < path.y)


func _get_cell(spot: Vector3) -> Vector2i:
	return Vector2i(floori(spot.x / GRASS_CELL), floori(spot.z / GRASS_CELL))


## A small bunch of bent, pointed blades.
static func make_tuft(random: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 11:
		var angle := random.randf() * TAU
		var root := Vector3(random.randf_range(-0.26, 0.26), 0.0, random.randf_range(-0.26, 0.26))
		var across := Vector3(cos(angle), 0.0, sin(angle)) * 0.015
		var lean := Vector3(-sin(angle), 0.0, cos(angle)) * random.randf_range(0.02, 0.09)
		var height := random.randf_range(0.08, 0.2)
		var middle := root + lean * 0.35 + Vector3.UP * height * 0.6
		var top := root + lean + Vector3.UP * height
		var corners := [root - across, root + across, middle - across * 0.7, middle + across * 0.7]
		for v: Array in [[corners[0], 0.0], [corners[1], 0.0], [corners[2], 0.6],
				[corners[1], 0.0], [corners[3], 0.6], [corners[2], 0.6],
				[corners[2], 0.6], [corners[3], 0.6], [top, 1.0]]:
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(0.0, v[1]))
			tool.add_vertex(v[0])
	return tool.commit()


## Adds a strip from one slice to the next. Each corner is (offset, height).
func _add_quad(tool: SurfaceTool, slice: int,
		left_a: Vector2, right_a: Vector2, left_b: Vector2, right_b: Vector2) -> void:
	var start := slice * _slice_length
	var end := start + _slice_length
	var corners := [
		[_beside(slice, left_a.x, left_a.y), Vector2(left_a.x, start)],
		[_beside(slice + 1, left_b.x, left_b.y), Vector2(left_b.x, end)],
		[_beside(slice + 1, right_b.x, right_b.y), Vector2(right_b.x, end)],
		[_beside(slice, right_a.x, right_a.y), Vector2(right_a.x, start)],
	]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(corners[corner][1])
		tool.add_vertex(corners[corner][0])


func _add_mesh(mesh_name: String, mesh: Mesh, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = mesh_name
	instance.mesh = mesh
	instance.material_override = material
	_generated.add_child(instance)
