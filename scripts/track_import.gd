@tool
extends EditorScenePostImport
## Runs when a track model is imported. The start of each part's name says what
## it is: Road, Ground and Solid can be driven on or hit. Decal is paint and tyre
## marks, and Decor is things like trees, which cars go through.
##
## Kerbs and gravel are inside the Road parts, and are found by their material. They get
## their own collision, because they feel different under the wheels.

## The start of the material names, for Nürburgring, Suzuka, Silverstone, Spa and the tracks of
## tools/build_circuits.py.
const KERBS: Array[String] = [
	"Object6321", "Object3521", "RMBL", "Curb_new", "Meshesroadrmbl", "Meshesgbrmrmbl", "KERB_",
]
## Rails and fences inside the Decor parts. Cars hit these, but not the rest of the decor:
## Monaco, Nürburgring, Suzuka, Silverstone and Spa.
const BARRIERS: Array[String] = [
	"mon_sidehills_tga.004_9", "mon_sidehills_tga.004_35", "mon_sidehills_tga.004_8",
	"Object2521Mtl", "TIESIWANG01", "metals1.003", "Meshesfncpostsfbxtexturedmaterialfence",
]


## The things in the way of the barriers, which are left out. See BarrierPlan.
const PLANS: String = "res://resources/tracks/barriers/%s.tres"
## A thing may be this much bigger than in the plan, in metres.
const ROUNDING: float = 0.02


func _post_import(scene: Node) -> Object:
	_clear_the_way(scene)
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var is_road := part.name.begins_with("Road")
		var is_ground := part.name.begins_with("Ground")
		if is_road or is_ground or part.name.begins_with("Solid"):
			_make_solid(scene, part, is_road)
		elif part.name.begins_with("Decor"):
			_make_barriers_solid(scene, part)
		if is_road or is_ground or part.name.begins_with("Decal"):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return scene


func _clear_the_way(scene: Node) -> void:
	var path := PLANS % get_source_file().get_file().get_basename()
	if not ResourceLoader.exists(path):
		return
	var plan := load(path) as BarrierPlan
	var boxes: Dictionary[String, Array] = {}
	for i in plan.taken_materials.size():
		var low := plan.taken_places[i * 2]
		var box := AABB(low, plan.taken_places[i * 2 + 1] - low).grow(ROUNDING)
		boxes.get_or_add(plan.taken_materials[i], []).append(box)
	for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("Solid") or part.name.begins_with("Decor"):
			_leave_out(part, boxes)


## Makes the model of a part again, without the triangles that are inside these boxes.
func _leave_out(part: MeshInstance3D, boxes: Dictionary[String, Array]) -> void:
	var better := ImporterMesh.new()
	var is_changed := false
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		var material := part.mesh.surface_get_material(surface)
		var its_name := material.resource_name if material != null else ""
		if boxes.has(its_name) and arrays[Mesh.ARRAY_INDEX] != null:
			var kept := _keep_outside(arrays, boxes[its_name], part.transform)
			is_changed = is_changed or kept.size() < (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		better.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material, its_name)
	if is_changed:
		# The simpler shapes for far away have to be made again too.
		better.generate_lods(60.0, 25.0, [])
		part.mesh = better.get_mesh()


func _keep_outside(arrays: Array, boxes: Array, place: Transform3D) -> PackedInt32Array:
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, corners.size(), 3):
		var a := place * spots[corners[i]]
		var b := place * spots[corners[i + 1]]
		var c := place * spots[corners[i + 2]]
		var is_inside := func(box: AABB) -> bool:
			return box.has_point(a) and box.has_point(b) and box.has_point(c)
		if not boxes.any(is_inside):
			kept.append_array([corners[i], corners[i + 1], corners[i + 2]])
	return kept


func _make_solid(scene: Node, part: MeshInstance3D, is_road: bool) -> void:
	var road := PackedVector3Array()
	var kerbs := PackedVector3Array()
	var other := PackedVector3Array()
	var grass := PackedVector3Array()
	for surface in part.mesh.get_surface_count():
		var faces := _get_faces(part.mesh, surface)
		var material := part.mesh.surface_get_material(surface)
		var its_name := material.resource_name if material != null else ""
		if Scenery.is_grass(its_name):
			grass.append_array(faces)
		elif not is_road or Scenery.starts_with_any(its_name, ModelTrack.GRAVEL):
			other.append_array(faces)
		elif Scenery.starts_with_any(its_name, KERBS):
			kerbs.append_array(faces)
		else:
			road.append_array(faces)
	_add_body(scene, part, "Body", road, [ModelTrack.ROAD_GROUP])
	_add_body(scene, part, "Kerbs", kerbs, [ModelTrack.ROAD_GROUP, ModelTrack.KERB_GROUP])
	_add_body(scene, part, "Ground", other, [])
	_add_body(scene, part, "Grass", grass, [ModelTrack.GRASS_GROUP])


func _make_barriers_solid(scene: Node, part: MeshInstance3D) -> void:
	var rails := PackedVector3Array()
	for surface in part.mesh.get_surface_count():
		var material := part.mesh.surface_get_material(surface)
		if material != null and Scenery.starts_with_any(material.resource_name, BARRIERS):
			rails.append_array(_get_faces(part.mesh, surface))
	_add_body(scene, part, "Barrier", rails, [])


## The corners of every triangle of one surface.
func _get_faces(mesh: Mesh, surface: int) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return points
	var faces := PackedVector3Array()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		faces.append(points[index])
	return faces


func _add_body(scene: Node, part: MeshInstance3D, its_name: String, faces: PackedVector3Array,
		groups: Array[StringName]) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.name = its_name
	for group in groups:
		body.add_to_group(group, true)
	part.add_child(body)
	body.add_child(collision)
	body.owner = scene
	collision.owner = scene
