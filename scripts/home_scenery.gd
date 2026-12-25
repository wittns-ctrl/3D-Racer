class_name HomeScenery
extends Node3D
## Everything around the home circuit: stands and pits at the start line, houses, a
## pavement, hedges, boards and trees. It builds itself along the track, so it still fits
## when you change the route. The models come from tools/build_scenery.py.

@export var track: Track

@export_group("Trees")
## How many trees grow near the road, and in the woods further away.
@export_range(0, 600, 10) var trees_near: int = 170
@export_range(0, 2000, 10) var trees_far: int = 1100
## How far away the woods end, in metres from the road.
@export_range(60.0, 400.0, 10.0, "suffix:m") var woods_end: float = 270.0

@export_group("Buildings")
## Where the stands are, in metres along the track.
@export var stands: Array[float] = [22.0, 54.0, 345.0]
## Where the pit building is.
@export var pits: float = 45.0
## Streets with houses: from and to, in metres along the track.
@export var streets: Array[Vector2] = [Vector2(92.0, 236.0), Vector2(655.0, 790.0)]

const TREES: PackedScene = preload("res://assets/scenery/trees.glb")
const BUILDINGS: PackedScene = preload("res://assets/scenery/buildings.glb")
const MATERIALS: String = "res://materials/scenery/%s.tres"
const KINDS: Array[String] = ["Linden", "Birch", "Spruce"]
## Up to how far away the full and the simple model of a tree is used.
const TREE_NEAR: float = 36.0
const TREE_MIDDLE: float = 85.0
const CELL: float = 40.0
## Colours for the walls of the houses.
const WALLS: Array[Color] = [
	Color(0.93, 0.87, 0.76), Color(0.82, 0.68, 0.45), Color(0.78, 0.79, 0.77), Color(0.80, 0.62, 0.52),
	Color(0.94, 0.92, 0.88), Color(0.63, 0.69, 0.66),
]
## The same numbers as STAND in tools/build_scenery.py.
const SEAT_ROWS: int = 12
const SEAT_RISE: float = 0.42
const SEAT_DEEP: float = 0.82
const SEAT_FIRST: float = 1.3
const SEAT_LENGTH: float = 30.0
## Middle of the pavement behind the barrier, and its width.
const PATH_OFFSET: float = 3.2
const PATH_WIDTH: float = 2.4
## The outside of this circuit is on the right.
const OUTSIDE: float = 1.0

var _random := RandomNumberGenerator.new()
var _plan := CrowdPlan.new()
var _trees: Node
var _buildings: Node
var _materials: Dictionary[String, Material] = {}
## Places that are taken: x, z and the radius.
var _taken: Array[Vector3] = []
var _road: PackedVector2Array = []


func _enter_tree() -> void:
	# The track plants its grass before this node is ready.
	var middle := track.road_width / 2.0 + track.barrier_gap + PATH_OFFSET
	track.path_edges = Vector2(middle - PATH_WIDTH / 2.0 - 0.1, middle + PATH_WIDTH / 2.0 + 0.1) * OUTSIDE
	track.paths.clear()
	for street in streets:
		track.paths.append(street + Vector2(-2.0, 2.0))


func _ready() -> void:
	# A child is ready before its parent, but the track has to measure its route first.
	if not track.is_node_ready():
		await track.ready
	_random.seed = 21
	_trees = TREES.instantiate()
	_buildings = BUILDINGS.instantiate()
	_use_materials(_trees)
	_use_materials(_buildings)
	for along in range(0, int(track.get_lap_length()), 4):
		var spot := track.get_spot(along, 0.0)
		_road.append(Vector2(spot.x, spot.z))
	_build_start()
	for street in streets:
		_build_street(street)
	_build_boards()
	_plant_trees()
	_add_onlookers()
	_trees.free()
	_buildings.free()
	var people := People.new()
	add_child(people)
	people.add_plan(_plan)


func _use_materials(models: Node) -> void:
	for part: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var its_name := part.mesh.surface_get_material(surface).resource_name
			if not _materials.has(its_name):
				_materials[its_name] = load(MATERIALS % its_name)
			part.mesh.surface_set_material(surface, _materials[its_name])


## Distance from the middle of the road to the barrier.
func _get_barrier() -> float:
	return track.road_width / 2.0 + track.barrier_gap


## A place beside the road that looks at it.
func _get_place(along: float, side: float) -> Transform3D:
	var spot := track.get_spot(along, side)
	var road := track.get_spot(along, 0.0)
	var way := road - spot
	spot.y = -0.03
	return Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), spot)


func _put(its_name: String, place: Transform3D, radius: float, solid: bool = true) -> MeshInstance3D:
	var model := _buildings.find_child(its_name, true, false).duplicate() as MeshInstance3D
	add_child(model)
	model.global_transform = place
	_taken.append(Vector3(place.origin.x, place.origin.z, radius))
	if solid:
		# A simple box is enough: cars only get here when they fly over the barrier.
		var size := model.mesh.get_aabb()
		var shape := BoxShape3D.new()
		shape.size = size.size
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = size.get_center()
		var body := StaticBody3D.new()
		body.add_child(collision)
		model.add_child(body)
	return model


## Gives the plaster walls of a house their own colour.
func _paint(model: MeshInstance3D, color: Color) -> void:
	for surface in model.mesh.get_surface_count():
		if model.mesh.surface_get_material(surface) == _materials["plaster"]:
			var walls := _materials["plaster"].duplicate() as StandardMaterial3D
			walls.albedo_color = color
			model.set_surface_override_material(surface, walls)


func _is_free(spot: Vector2, radius: float) -> bool:
	for place in _taken:
		if spot.distance_to(Vector2(place.x, place.y)) < radius + place.z:
			return false
	return _get_road_distance(spot) > _get_barrier() + radius + 1.0


func _get_road_distance(spot: Vector2) -> float:
	var nearest := INF
	for point in _road:
		nearest = minf(nearest, spot.distance_squared_to(point))
	return sqrt(nearest)


func _build_start() -> void:
	for along in stands:
		var place := _get_place(along, OUTSIDE * (_get_barrier() + 3.0))
		_put("Stand", place, 17.0)
		_fill_stand(place)
	_put("Pits", _get_place(pits, -OUTSIDE * (_get_barrier() + 12.0)), 23.0)
	var line := track.get_spot(track.start_line, 0.0)
	var way := track.get_spot(track.start_line + 1.0, 0.0) - line
	var gantry := Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.z)), line)
	_put("Gantry", gantry, 0.0, false).add_child(StartLights.new())


## Most seats are taken.
func _fill_stand(stand: Transform3D) -> void:
	var look := stand.basis.get_euler().y
	for row in SEAT_ROWS:
		for block in 3:
			for seat in 16:
				# People come in small groups.
				if _random.randf() < 0.3 + 0.35 * sin(row * 1.7 + block * 9.0 + floorf(seat / 3.0) * 2.1):
					continue
				var x := -SEAT_LENGTH / 2.0 + 0.6 + block * 9.8 + seat * 0.56 + 0.23
				var feet := stand * Vector3(x, SEAT_FIRST + row * SEAT_RISE, -row * SEAT_DEEP - 0.36)
				if _random.randf() < 0.1:
					_plan.standing.append(Vector4(feet.x, feet.y, feet.z, look))
				else:
					_plan.sitting.append(Vector4(feet.x, feet.y, feet.z, look))


## Houses, hedges in front of them, and a pavement with walkers.
func _build_street(street: Vector2) -> void:
	var barrier := _get_barrier()
	var path := PackedVector3Array()
	var along := street.x
	while along <= street.y:
		path.append(track.get_spot(along, OUTSIDE * (barrier + PATH_OFFSET)))
		along += 4.0
	_plan.walks.append(path)
	_build_path(street)
	for n in 2:
		along = street.x + 10.0
		var number := _random.randi() % 3
		while along < street.y - 6.0:
			var its_name := "House_%d" % (number % 3)
			var deep := barrier + (17.0 if n == 0 else 45.0) + _random.randf_range(0.0, 4.0)
			if n == 1 and number % 2 == 0:
				its_name = "Flats"
			var radius := 15.0 if its_name == "Flats" else 8.0
			var place := _get_place(along, OUTSIDE * deep)
			if _is_free(Vector2(place.origin.x, place.origin.z), radius):
				place.basis = place.basis.rotated(Vector3.UP, _random.randf_range(-0.08, 0.08))
				_paint(_put(its_name, place, radius), WALLS[number % WALLS.size()])
				if n == 0:
					_add_hedges(along, barrier + 7.4)
			along += 30.0 if its_name == "Flats" else _random.randf_range(17.0, 22.0)
			number += 1


func _add_hedges(along: float, offset: float) -> void:
	# With a gap for the garden gate.
	for step: float in [-6.4, -2.6, 3.0, 6.8]:
		var place := _get_place(along + step, OUTSIDE * offset)
		var hedge := (_trees.find_child("Hedge_0", true, false) as MeshInstance3D).duplicate() as MeshInstance3D
		add_child(hedge)
		hedge.global_transform = place
		hedge.visibility_range_end = 120.0
		_taken.append(Vector3(place.origin.x, place.origin.z, 2.0))


## A flat strip of concrete beside the barrier.
func _build_path(street: Vector2) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := OUTSIDE * (_get_barrier() + PATH_OFFSET - PATH_WIDTH / 2.0)
	var outer := OUTSIDE * (_get_barrier() + PATH_OFFSET + PATH_WIDTH / 2.0)
	var along := street.x - 2.0
	while along < street.y + 2.0:
		var corners: Array[Vector3] = [
			track.get_spot(along, inner), track.get_spot(along + 2.0, inner),
			track.get_spot(along + 2.0, outer), track.get_spot(along, outer)]
		for corner: int in [0, 1, 2, 0, 2, 3]:
			var spot := corners[corner]
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(spot.x, spot.z) / 2.0)
			tool.add_vertex(spot + Vector3.DOWN * 0.012)
		along += 2.0
	var path := MeshInstance3D.new()
	path.mesh = tool.commit()
	path.material_override = load(MATERIALS % "concrete")
	path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(path)


## Boards stand behind the barrier where the road turns, and across from the stands.
func _build_boards() -> void:
	var number := 0
	var along := 8.0
	while along < track.get_lap_length() - 8.0:
		var is_corner := track.get_bend(along) > 0.008
		var is_start := along < 88.0
		if is_corner or is_start:
			var side := -OUTSIDE if is_start else -signf(track.get_signed_bend(along)) * -1.0
			var place := _get_place(along, side * (_get_barrier() + 1.1))
			if _is_free_for_board(place.origin):
				_put("Board_%d" % (number % 6), place, 0.0, false)
				number += 1
		along += 7.0 if is_start else 13.0


func _is_free_for_board(spot: Vector3) -> bool:
	return _get_road_distance(Vector2(spot.x, spot.z)) > _get_barrier() + 0.4


## Small groups behind the barrier, where there is something to see.
func _add_onlookers() -> void:
	var along := 90.0
	while along < track.get_lap_length() - 20.0:
		along += _random.randf_range(6.0, 26.0)
		var in_street := streets.any(func(street: Vector2) -> bool:
			return along > street.x and along < street.y)
		for n in _random.randi_range(1, 5):
			var offset := _get_barrier() + (4.9 if in_street else 1.7) + _random.randf_range(0.0, 1.5)
			var place := _get_place(along + n * _random.randf_range(0.6, 0.9), OUTSIDE * offset)
			var spot := place.origin
			if _get_road_distance(Vector2(spot.x, spot.z)) < _get_barrier() + 1.0:
				continue
			_plan.standing.append(Vector4(spot.x, spot.y, spot.z, place.basis.get_euler().y))


func _plant_trees() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.012
	var cells: Dictionary[Vector3i, Array] = {}
	var middle := Vector2.ZERO
	for point in _road:
		middle += point / _road.size()
	var planted := 0
	for attempt in (trees_near + trees_far) * 12:
		if planted >= trees_near + trees_far:
			break
		var is_near := planted < trees_near
		var spot := Vector2.ZERO
		if is_near:
			var along := _random.randf() * track.get_lap_length()
			var side := OUTSIDE if _random.randf() < 0.62 else -OUTSIDE
			var place := track.get_spot(along, side * (_get_barrier() + _random.randf_range(5.0, 38.0)))
			spot = Vector2(place.x, place.z)
		else:
			spot = middle + Vector2.from_angle(_random.randf() * TAU) * _random.randf_range(90.0, 420.0)
			var far := _get_road_distance(spot)
			if far < 55.0 or far > woods_end or noise.get_noise_2dv(spot) < -0.02 - far / woods_end * 0.25:
				continue
		if not _is_free(spot, 3.4 if is_near else 2.6):
			continue
		_taken.append(Vector3(spot.x, spot.y, 1.6))
		# Spruces grow together, and so do the others.
		var kind := 2 if noise.get_noise_2dv(spot * 0.6 + Vector2(900.0, 0.0)) > 0.08 else _random.randi() % 2
		var size := _random.randf_range(0.7, 1.25)
		var turn := Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(size, size * _random.randf_range(0.9, 1.15), size))
		var cell := Vector3i(floori(spot.x / CELL), floori(spot.y / CELL), kind)
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(Transform3D(turn, Vector3(spot.x, -0.03, spot.y)))
		planted += 1
	for cell in cells:
		var places: Array[Transform3D] = []
		places.assign(cells[cell])
		_add_trees(KINDS[cell.z], places)


func _add_trees(kind: String, places: Array[Transform3D]) -> void:
	var middle := Vector3.ZERO
	for place in places:
		middle += place.origin / places.size()
	for level in 3:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = (_trees.find_child("%s_%d" % [kind, level], true, false) as MeshInstance3D).mesh
		multimesh.instance_count = places.size()
		for i in places.size():
			multimesh.set_instance_transform(i, Transform3D(places[i].basis, places[i].origin - middle))
		var group := MultiMeshInstance3D.new()
		group.multimesh = multimesh
		group.position = middle
		group.visibility_range_begin = [0.0, TREE_NEAR, TREE_MIDDLE][level]
		group.visibility_range_end = [TREE_NEAR, TREE_MIDDLE, 0.0][level]
		if level == 2:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
