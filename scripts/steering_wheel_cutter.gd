@tool
class_name SteeringWheelCutter
## Most car models have their steering wheel melted into the body, so it can't turn. This
## cuts it out when Godot imports the model. The wheel becomes its own part, named
## SteeringWheel, that turns around its Z axis.

## Where a wheel is: its middle, how far it leans back in degrees, its radius, and how far
## its parts reach towards the driver and towards the dashboard. All in metres.
const PLACES: Dictionary[String, Array] = {
	"ferrari_296": [Vector3(0.344, 0.735, 0.478), 10.1, 0.200, 0.12, 0.11],
	"corvette_c7": [Vector3(0.427, 0.802, 0.222), 16.4, 0.185, 0.12, 0.26],
	"bmw_m4": [Vector3(0.376, 0.875, 0.258), 21.3, 0.200, 0.12, 0.08],
	"shelby_gt500": [Vector3(0.363, 0.874, 0.165), 17.0, 0.200, 0.12, 0.13],
	"lotus_emeya": [Vector3(0.387, 0.964, 0.494), 18.2, 0.205, 0.12, 0.10],
	"amg_gt3": [Vector3(0.391, 0.710, -0.244), 0.0, 0.185, 0.10, 0.15],
	"mustang_gt3": [Vector3(0.320, 0.790, -0.130), 7.7, 0.215, 0.10, 0.07],
	"gtr_r34": [Vector3(-0.321, 0.790, 0.263), 10.6, 0.205, 0.10, 0.07],
	"rally_car": [Vector3(0.374, 0.845, 0.223), 10.7, 0.180, 0.10, 0.08],
	"zonda": [Vector3(0.321, 0.656, 0.643), 15.1, 0.200, 0.12, 0.09],
	"ferrari_fxxk": [Vector3(0.323, 0.661, 0.574), 16.0, 0.240, 0.12, 0.10],
	"leaf_nismo": [Vector3(-0.327, 0.724, 0.561), 15.2, 0.190, 0.10, 0.10],
	"viper_acr": [Vector3(0.388, 0.764, -0.112), 18.1, 0.200, 0.12, 0.09],
	"rx7_bn": [Vector3(0.385, 0.721, 0.114), 21.5, 0.190, 0.12, 0.11],
	"aston_db12": [Vector3(0.380, 0.876, 0.073), 14.4, 0.200, 0.12, 0.11],
	"mclaren_p1": [Vector3(0.318, 0.711, 0.585), 16.8, 0.195, 0.12, 0.11],
	"huracan": [Vector3(0.365, 0.685, 0.478), 15.9, 0.200, 0.12, 0.10],
	"supra": [Vector3(0.375, 0.790, 0.000), 17.0, 0.205, 0.12, 0.12],
	"gtr_gt1": [Vector3(-0.366, 0.858, 0.133), 5.6, 0.190, 0.10, 0.08],
	"kia_k4": [Vector3(0.360, 0.900, 0.402), 19.0, 0.205, 0.12, 0.13],
}
## Corners closer together than this belong together, in metres.
const WELD: float = 0.0002


static func cut(scene: Node, car: String) -> void:
	if not PLACES.has(car):
		return
	var body := scene.find_child("Body", true, false) as MeshInstance3D
	var place: Array = PLACES[car]
	# The Z axis of the wheel points at the driver.
	var pivot := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(place[1])) * Basis(Vector3.UP, PI), place[0])
	var to_pivot := pivot.affine_inverse() * _get_place(body, scene)
	var rest := ImporterMesh.new()
	var wheel := ImporterMesh.new()
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var material := body.mesh.surface_get_material(surface)
		var kept := PackedInt32Array()
		var taken := PackedInt32Array()
		_sort(arrays, to_pivot, place, kept, taken)
		if not kept.is_empty():
			_add(rest, arrays, kept, material, Transform3D.IDENTITY)
		if not taken.is_empty():
			_add(wheel, arrays, taken, material, to_pivot)
	if wheel.get_surface_count() == 0:
		push_error("No steering wheel found in %s." % car)
		return
	rest.generate_lods(60.0, 25.0, [])
	var mesh := rest.get_mesh()
	mesh.shadow_mesh = _make_shadow_mesh(rest)
	body.mesh = mesh
	var part := MeshInstance3D.new()
	part.name = "SteeringWheel"
	part.mesh = wheel.get_mesh()
	part.transform = pivot
	scene.add_child(part)
	part.owner = scene


## Shares the triangles between the wheel and the rest. A loose piece of the model belongs to
## the wheel when all of it is inside the wheel's cylinder.
static func _sort(arrays: Array, to_pivot: Transform3D, place: Array, kept: PackedInt32Array,
		taken: PackedInt32Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inside := PackedByteArray()
	inside.resize(points.size())
	var parents := PackedInt32Array()
	parents.resize(points.size())
	var spots: Dictionary[Vector3i, int] = {}
	for i in points.size():
		var spot := to_pivot * points[i]
		inside[i] = int(Vector2(spot.x, spot.y).length() < place[2] \
				and spot.z < place[3] and spot.z > -place[4])
		parents[i] = spots.get_or_add(Vector3i((points[i] / WELD).round()), i)
	for i in range(0, indices.size(), 3):
		var first := _find(parents, indices[i])
		for k in [1, 2]:
			parents[_find(parents, indices[i + k])] = first
	var is_outside: Dictionary[int, bool] = {}
	for i in points.size():
		if inside[i] == 0:
			is_outside[_find(parents, i)] = true
	for i in range(0, indices.size(), 3):
		var list := kept if is_outside.has(_find(parents, indices[i])) else taken
		for k in 3:
			list.append(indices[i + k])


static func _find(parents: PackedInt32Array, index: int) -> int:
	while parents[index] != index:
		parents[index] = parents[parents[index]]
		index = parents[index]
	return index


## Adds only the corners that these triangles use.
static func _add(mesh: ImporterMesh, arrays: Array, indices: PackedInt32Array, material: Material,
		move: Transform3D) -> void:
	var tool := SurfaceTool.new()
	var part := arrays.duplicate()
	part[Mesh.ARRAY_INDEX] = indices
	# Some models carry extra numbers that no material uses, in a form Godot can't add again.
	for extra in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):
		part[extra] = null
	var whole := ArrayMesh.new()
	whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
	tool.append_from(whole, 0, move)
	# Taking the triangles apart and joining them again drops the corners nobody uses.
	tool.deindex()
	tool.index()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays(), [], {}, material,
			material.resource_name if material != null else "")


## A simpler copy with only the shape, which Godot draws for shadows and depth. Godot makes
## one for every model it imports, but not for a mesh that was changed afterwards.
static func _make_shadow_mesh(mesh: ImporterMesh) -> ArrayMesh:
	var shadow := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.get_surface_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var spots: Dictionary[Vector3, int] = {}
		var joined := PackedVector3Array()
		var new_index := PackedInt32Array()
		for point in points:
			if not spots.has(point):
				spots[point] = joined.size()
				joined.append(point)
			new_index.append(spots[point])
		# The simpler shapes for far away have to match those of the real mesh.
		var lods: Dictionary = {}
		for lod in mesh.get_surface_lod_count(surface):
			lods[mesh.get_surface_lod_size(surface, lod)] = _swap(
					mesh.get_surface_lod_indices(surface, lod), new_index)
		var part: Array = []
		part.resize(Mesh.ARRAY_MAX)
		part[Mesh.ARRAY_VERTEX] = joined
		part[Mesh.ARRAY_INDEX] = _swap(arrays[Mesh.ARRAY_INDEX], new_index)
		shadow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part, [], lods)
	return shadow


static func _swap(indices: PackedInt32Array, new_index: PackedInt32Array) -> PackedInt32Array:
	var swapped := PackedInt32Array()
	swapped.resize(indices.size())
	for i in indices.size():
		swapped[i] = new_index[indices[i]]
	return swapped


static func _get_place(part: Node3D, scene: Node) -> Transform3D:
	var place := part.transform
	var parent := part.get_parent()
	while parent != null and parent != scene:
		place = (parent as Node3D).transform * place
		parent = parent.get_parent()
	return (scene as Node3D).transform * place
