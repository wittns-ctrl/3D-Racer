extends SceneTree
## Makes the simple car models that the game shows far away and uses for shadows. See
## scripts/far_car.gd. Run it again after adding or changing a car:
## godot --headless --path . -s tools/build_far_cars.gd -- la_ferrari bmw_m4   (or no names: all)
##
## It keeps only what can be seen from outside, joins everything within a few centimetres,
## and stores the colours of the pictures in the corners of the triangles.

const FOLDER: String = "res://resources/cars/far/"
## Everything inside a cube of this size becomes one point, in metres.
const CELL: float = 0.062
const DIRECTIONS: int = 28
## Triangles that end up in the same place count as hidden after this many are hidden.
const MOST_TRIES: int = 3
const GLASS := Color(0.05, 0.06, 0.07, 0.12)
## See-through parts below this height cover lamps. They are left out.
const LOWEST_WINDOW: float = 0.72
const PICTURE_SIZE: int = 256


class JoinedCorner:
	var normal := Vector3.ZERO
	var color := Vector4.ZERO
	var lamp: float = 0.0
	var count: int = 0
	var index: int = -1


func _initialize() -> void:
	_build_all()


func _build_all() -> void:
	await process_frame
	var wanted := OS.get_cmdline_user_args()
	for car: Array in CarList.ALL:
		var path := CarList.FOLDER + String(car[0]) + ".tres"
		if path in CarList.paths and (wanted.is_empty() or car[0] in wanted):
			await _build(car[0], load(path) as CarSpec)
	quit()


func _build(id: String, spec: CarSpec) -> void:
	# The whole car, so every part is in its place.
	var car := (load("res://scenes/car.tscn") as PackedScene).instantiate() as Car
	car.spec = spec
	car.freeze = true
	root.add_child(car)
	await process_frame
	var to_car := car.global_transform.affine_inverse()
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var kinds := PackedByteArray()
	var paints: Dictionary[String, int] = {}
	for part: MeshInstance3D in car.get_node("Visuals/Model").find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			_add_part(part, to_car * part.global_transform, faces, normals, colors, kinds, paints)
	for wheel in car.get_node("Visuals").get_children():
		if wheel.name not in ["Model", "ContactShadow", "FarCar"]:
			for part: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false):
				_add_part(part, to_car * part.global_transform, faces, normals, colors, kinds, paints)
	var paint := ""
	for name in paints:
		if paint == "" or paints[name] > paints[paint]:
			paint = name
	var paint_kind := 2 + paints.keys().find(paint)
	var mesh := _simplify(faces, normals, colors, kinds, paint_kind if paint != "" else 255, paint)
	ResourceSaver.save(mesh, FOLDER + id + ".res", ResourceSaver.FLAG_COMPRESS)
	var count := 0
	for surface in mesh.get_surface_count():
		count += mesh.surface_get_array_index_len(surface) / 3
	print("%s: %d triangles instead of %d, paint: %s" % [id, count, faces.size() / 3, paint])
	car.free()


## kinds: 0 = ordinary, 1 = lamp, 2 and up = plain paint, one number for each name.
func _add_part(part: MeshInstance3D, place: Transform3D, faces: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, kinds: PackedByteArray, paints: Dictionary[String, int]) -> void:
	var turn := place.basis.inverse().transposed()
	for surface in part.mesh.get_surface_count():
		if part.mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		# The plain material of the model, before CarLook improved it.
		var material := part.mesh.surface_get_material(surface)
		var arrays := part.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ways: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null \
				else PackedInt32Array(range(points.size()))
		var name := material.resource_name if material != null else ""
		var old := material as BaseMaterial3D
		var color := Color(0.5, 0.5, 0.5)
		var roughness := 0.5
		var picture: Image = null
		var kind := 0
		var is_window := false
		if old != null:
			color = old.albedo_color
			roughness = clampf(old.roughness, 0.15, 1.0)
			picture = _get_picture(old.albedo_texture)
			if name in CarLook.WHOLE_LAMPS or name in CarLook.LAMP_PICTURES:
				kind = 1
			elif old.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and color.a < 0.75:
				is_window = true
			elif name.begins_with("paint") and picture == null:
				if not paints.has(name):
					paints[name] = 0
				kind = 2 + paints.keys().find(name)
				paints[name] += indices.size()
		elif part.get_active_material(surface) is ShaderMaterial:
			var now := part.get_active_material(surface) as ShaderMaterial
			if name == "":
				name = now.resource_name
			var its_color: Variant = now.get_shader_parameter("paint_color")
			color = its_color if its_color is Color else Color(0.04, 0.04, 0.04)
			roughness = 0.3 if its_color is Color else 0.8
			if name.begins_with("paint"):
				if not paints.has(name):
					paints[name] = 0
				kind = 2 + paints.keys().find(name)
				paints[name] += indices.size()
		for i in indices.size():
			if i % 3 == 0 and is_window:
				var middle := (place * points[indices[i]] + place * points[indices[i + 1]] + place * points[indices[i + 2]]) / 3.0
				if middle.y < LOWEST_WINDOW:
					continue
			elif is_window and faces.size() % 3 == 0:
				continue
			var at := indices[i]
			faces.append(place * points[at])
			normals.append((turn * ways[at]).normalized())
			var here := color
			if picture != null and at < uvs.size():
				var uv := uvs[at] * Vector2(old.uv1_scale.x, old.uv1_scale.y) + Vector2(old.uv1_offset.x, old.uv1_offset.y)
				here = picture.get_pixel(posmod(int(uv.x * picture.get_width()), picture.get_width()),
						posmod(int(uv.y * picture.get_height()), picture.get_height())) * color
			colors.append(GLASS if is_window else Color(here.r, here.g, here.b, roughness))
			if i % 3 == 0:
				kinds.append(kind)


func _get_picture(texture: Texture2D) -> Image:
	if texture == null:
		return null
	var picture := texture.get_image()
	if picture == null or picture.is_empty():
		return null
	picture = picture.duplicate()
	if picture.is_compressed():
		picture.decompress()
	picture.clear_mipmaps()
	picture.convert(Image.FORMAT_RGBA8)
	picture.resize(mini(picture.get_width(), PICTURE_SIZE), mini(picture.get_height(), PICTURE_SIZE), Image.INTERPOLATE_TRILINEAR if picture.get_width() <= PICTURE_SIZE else Image.INTERPOLATE_LANCZOS)
	return picture


func _simplify(faces: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		kinds: PackedByteArray, paint_kind: int, paint: String) -> ArrayMesh:
	var whole := TriangleMesh.new()
	whole.create_from_faces(faces)
	var ways: Array[Vector3] = []
	for i in DIRECTIONS:
		# Spread evenly, from a little below the horizon to straight up.
		var up := lerpf(-0.12, 0.98, (i + 0.5) / DIRECTIONS)
		var turn := i * 2.39996
		ways.append(Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up)))
	var middles: Dictionary[Vector3i, Vector4] = {}
	# One list of corners and triangles for the paint, and one for the rest.
	var corners: Array[Dictionary] = [{}, {}]
	var triangles: Array[Dictionary] = [{}, {}]
	var last_free := 0
	var hidden: Dictionary[Vector4i, int] = {}
	for i in kinds.size():
		var a := faces[i * 3]
		var b := faces[i * 3 + 1]
		var c := faces[i * 3 + 2]
		var middle := (a + b + c) / 3.0
		var list := 0 if kinds[i] == paint_kind else 1
		var place := Vector4i(floori(middle.x / CELL), floori(middle.y / CELL), floori(middle.z / CELL), list)
		var tries: int = hidden.get(place, 0)
		# Below 0: this place can be seen, so everything in it counts.
		var is_seen := tries < 0
		for n in DIRECTIONS if tries >= 0 and tries < MOST_TRIES else 0:
			# The way that was free for the last triangle is probably free for its neighbour.
			var way := ways[(last_free + n) % DIRECTIONS]
			if whole.intersect_segment(middle + way * 0.012, middle + way * 9.0).is_empty():
				last_free = (last_free + n) % DIRECTIONS
				is_seen = true
				break
		if not is_seen:
			hidden[place] = tries + 1
			continue
		hidden[place] = -1
		var keys: Array[Vector4i] = []
		var cells: Array[Vector3i] = []
		for k in 3:
			var spot := faces[i * 3 + k]
			var cell := Vector3i((spot / CELL).floor())
			cells.append(cell)
			middles[cell] = middles.get(cell, Vector4.ZERO) + Vector4(spot.x, spot.y, spot.z, 1.0)
			var normal := normals[i * 3 + k]
			var axis := normal.abs().max_axis_index()
			var its_color := colors[i * 3 + k]
			var shade := 0 if list == 0 else (1 + int(its_color.get_luminance() > 0.25) + 2 * int(kinds[i] == 1))
			keys.append(Vector4i(cell.x, cell.y, cell.z, axis * 2 + int(normal[axis] > 0.0) + 8 * shade))
			if not corners[list].has(keys[k]):
				corners[list][keys[k]] = JoinedCorner.new()
			var corner: JoinedCorner = corners[list][keys[k]]
			corner.normal += normal
			corner.color += Vector4(its_color.r, its_color.g, its_color.b, its_color.a)
			corner.lamp += float(kinds[i] == 1)
			corner.count += 1
		if cells[0] == cells[1] or cells[1] == cells[2] or cells[0] == cells[2]:
			continue
		var sorted := cells.duplicate()
		sorted.sort()
		triangles[list][str(sorted)] = keys
	var mesh := ArrayMesh.new()
	for list in 2:
		if triangles[list].is_empty():
			continue
		var points := PackedVector3Array()
		var ends := PackedVector3Array()
		var shades := PackedColorArray()
		var lamps := PackedVector2Array()
		var indices := PackedInt32Array()
		for keys: Array in triangles[list].values():
			for key: Vector4i in keys:
				var corner: JoinedCorner = corners[list][key]
				if corner.index < 0:
					corner.index = points.size()
					var sum := middles[Vector3i(key.x, key.y, key.z)]
					points.append(Vector3(sum.x, sum.y, sum.z) / sum.w)
					ends.append(corner.normal.normalized() if corner.normal.length() > 0.01 else Vector3.UP)
					var color := corner.color / corner.count
					shades.append(Color(color.x, color.y, color.z, color.w))
					lamps.append(Vector2(corner.lamp / corner.count, 0.0))
				indices.append(corner.index)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = ends
		arrays[Mesh.ARRAY_INDEX] = indices
		if list == 1:
			arrays[Mesh.ARRAY_COLOR] = shades
			arrays[Mesh.ARRAY_TEX_UV] = lamps
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, paint if list == 0 else "rest")
	return mesh
