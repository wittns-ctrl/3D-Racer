@tool
class_name ModelTrack
extends Track
## A circuit made from a downloaded 3D model. The model is already the road, so
## this only knows the route: where the middle of the road is, all the way round.
## `track_import.gd` marks which parts of the model are road when it is imported.

## The parts of the model that are road are in this group.
const ROAD_GROUP: StringName = &"road_surface"
## Those that are kerbs are in this one too.
const KERB_GROUP: StringName = &"kerb_surface"
## The start of the names of gravel materials. Gravel is no road, so it has no puddles.
const GRAVEL: Array[String] = ["Object821", "Meshesblyatcatimport2grvl", "GRVL_MOTEGI", "GRAVEL_"]
## The start of the names of pavements. They feel like a road, but keep their own look.
const PAVEMENTS: Array[String] = ["PAVE_"]
## Ground where grass blades grow.
const GRASS_GROUP: StringName = &"grass_surface"
const ROAD_SHADER: Shader = preload("res://shaders/track_road.gdshader")
const STONES: Dictionary[String, Texture2D] = {
	"color_map": preload("res://assets/textures/asphalt_track/asphalt_track_diff_4k.jpg"),
	"normal_map": preload("res://assets/textures/asphalt_track/asphalt_track_nor_gl_4k.png"),
	"roughness_map": preload("res://assets/textures/asphalt_track/asphalt_track_rough_4k.png"),
}

## Where people stand and sit. Made by tools/place_people.gd.
@export var people: CrowdPlan
## Where the barriers stand. Made by tools/build_barriers.py. Motor City has them in its model.
@export var barriers: BarrierPlan

@export_group("Road surface")
## 0 = dry, 1 = flooded. Tyres grip less in puddles.
@export_range(0.0, 1.0, 0.05) var wetness: float = 0.15
## Cracks sealed with tar.
@export_range(0.0, 1.0, 0.05) var cracks: float = 0.6

@export_group("Night lamps")
## Distance between two lamps along the road. They are only there at night. 0 = no lamps.
@export_range(0.0, 200.0, 5.0, "suffix:m") var night_lamp_spacing: float = 42.0
@export_range(4.0, 20.0, 0.5, "suffix:m") var night_lamp_height: float = 9.0
## Pale roads need less light.
@export_range(0.1, 2.0, 0.05) var night_lamp_strength: float = 1.0

## Looking for the edge of the road: in steps of this, and not further than this.
const EDGE_STEP: float = 0.75
const FURTHEST_EDGE: float = 15.0
## A lamp stands this far behind the edge.
const LAMP_ROOM: float = 0.7
## Below a roof that is lower than this, the lamps hang on it.
const ROOF_HEIGHT: float = 12.0
## A barrier this close to the road gets the lamps behind it.
const WALL_SEARCH: float = 12.0
## The middle of a rival's car stays this far away from a barrier.
const CAR_ROOM: float = 1.5

var _blades: TrackGrass


func build() -> void:
	_racing_line = null
	_measure()
	if not Engine.is_editor_hint():
		Scenery.improve(self)
		_improve_road()
		if barriers != null:
			add_child(TrackBarrier.make(barriers.left, false))
			add_child(TrackBarrier.make(barriers.right, true))
		_blades = TrackGrass.new(self)
		add_child(_blades)
		if people != null:
			var crowd := People.new()
			add_child(crowd)
			crowd.add_plan(people)
		_add_rubber()
		if DayAndNight.is_night and night_lamp_spacing > 0.0:
			_add_night_lamps()


## Swaps the plain road materials for ones with stones, tar and puddles.
func _improve_road() -> void:
	var made: Dictionary[Material, ShaderMaterial] = {}
	for part: MeshInstance3D in find_children("Road*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			var old := part.mesh.surface_get_material(surface) as BaseMaterial3D
			if old == null or old.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
					or part.get_surface_override_material(surface) != null \
					or Scenery.starts_with_any(old.resource_name, GRAVEL + PAVEMENTS):
				continue
			if not made.has(old):
				made[old] = _make_road(old)
			part.set_surface_override_material(surface, made[old])


func set_grass_quality(amount: float, view_distance: float) -> void:
	TrackGrass.MATERIAL.set_shader_parameter("fade_start", view_distance * 0.5)
	TrackGrass.MATERIAL.set_shader_parameter("fade_end", view_distance)
	_blades.set_quality(amount, view_distance)


## The height of the road can be measured only when the physics has started.
func _add_rubber() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	add_child(RubberLine.make(self, _find_height))


## Lamps on both sides in turns, and three times as many on the ceiling in tunnels.
## Stays clear of barriers that are close to the road.
func _get_line_room(side: float) -> PackedFloat32Array:
	var room := super(side)
	if barriers == null:
		return room
	var line := barriers.left if side < 0.0 else barriers.right
	var count := _points.size()
	for i in count:
		var nearest := roundi(i * line.size() / float(count))
		for n in range(nearest - 6, nearest + 7):
			var away := line[posmod(n, line.size())] - _points[i]
			away.y = 0.0
			var aside := away.dot(_rights[i]) * side
			if aside > 0.0 and away.length_squared() - aside * aside < 9.0:
				room[i] = minf(room[i], maxf(aside - CAR_ROOM, 0.3))
	return room


func _add_night_lamps() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var posts: Array[Transform3D] = []
	var aims: Array[Vector3] = []
	var ceilings: Array[Transform3D] = []
	var count := maxi(roundi(get_lap_length() / night_lamp_spacing), 1) * 3
	var side := 1.0
	var is_due := false
	for n in count:
		var along := n * get_lap_length() / count
		var road := get_spot(along, 0.0)
		var roof := _cast(road + Vector3.UP, road + Vector3.UP * ROOF_HEIGHT)
		if not roof.is_empty():
			var ahead := get_spot(along + 1.0, 0.0) - road
			var look := Basis(Vector3.UP, atan2(ahead.x, ahead.z))
			ceilings.append(Transform3D(look, roof.position + Vector3.DOWN * 0.08))
			is_due = false
			continue
		is_due = is_due or n % 3 == 0
		if not is_due:
			continue
		for try_side: float in [-side, side]:
			var foot := _find_lamp_place(along, try_side)
			if foot == Vector3.INF:
				continue
			# The arm points along -X, towards the road.
			var away := foot - road
			away.y = 0.0
			away = away.normalized()
			posts.append(Transform3D(Basis(away, Vector3.UP, away.cross(Vector3.UP)), foot))
			aims.append(road)
			side = try_side
			is_due = false
			break
	var beside := StreetLamps.make(posts, night_lamp_height)
	beside.aim(aims, night_lamp_strength)
	add_child(beside)
	add_child(StreetLamps.make(ceilings, 0.0))


## The first free place beside the road, or INF if there is none. Behind the barrier is best,
## and on top of it is next.
## Without a barrier the lamp stands well away from the road.
func _find_lamp_place(along: float, side: float) -> Vector3:
	var edge := 2.0
	while edge < FURTHEST_EDGE:
		var spot := get_spot(along, side * edge)
		var hit := _cast(spot + Vector3.UP * 2.0, spot + Vector3.DOWN * 2.0)
		if hit.is_empty() or not (hit.collider as Node).is_in_group(ROAD_GROUP):
			break
		edge += EDGE_STEP
	var rooms: Array[float] = [4.0, 2.5, 1.3, 0.4]
	var start := get_spot(along, 0.0)
	start.y = _find_height(start) + 0.6
	var end := get_spot(along, side * (edge + WALL_SEARCH))
	end.y = start.y
	var wall := _cast(start, end)
	var distance := INF
	if not wall.is_empty():
		distance = start.distance_to(wall.position) - edge
		rooms = [distance + LAMP_ROOM, distance + LAMP_ROOM * 2.0, distance + TrackBarrier.THICKNESS / 2.0]
	for room in rooms:
		var spot := get_spot(along, side * (edge + room))
		var hit := _cast(spot + Vector3.UP * 2.5, spot + Vector3.DOWN * 2.5)
		if hit.is_empty() or _is_near_road(hit.position, minf(edge, 5.2)):
			continue
		# In a town the pavement counts as road, so there a lamp may stand against the wall.
		if (hit.collider as Node).is_in_group(ROAD_GROUP) and (wall.is_empty() or room > distance):
			continue
		# Nothing may hang over it, or it would stick through a roof or a stand.
		var top: Vector3 = hit.position + Vector3.UP * (night_lamp_height + 1.0)
		var first := _cast(top, hit.position + Vector3.DOWN * 0.5)
		if not first.is_empty() and absf(first.position.y - hit.position.y) < 0.3:
			return hit.position
	return Vector3.INF


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, to)
	var exclude: Array[RID] = []
	for car: PhysicsBody3D in get_tree().get_nodes_in_group("cars"):
		exclude.append(car.get_rid())
	ray.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(ray)


func _find_height(spot: Vector3) -> float:
	var hit := _cast(spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 1.5)
	return spot.y if hit.is_empty() else (hit.position as Vector3).y


func _make_road(old: BaseMaterial3D) -> ShaderMaterial:
	var road := ShaderMaterial.new()
	road.shader = ROAD_SHADER
	road.set_shader_parameter("picture", old.albedo_texture)
	road.set_shader_parameter("picture_tint", old.albedo_color)
	for map in STONES:
		road.set_shader_parameter(map, STONES[map])
	road.set_shader_parameter("wetness", wetness)
	road.set_shader_parameter("cracks", cracks)
	return road


## The road can be any width here, so ask what the wheel is standing on.
func get_surface(wheel: CarWheel) -> CarWheel.Surface:
	var ground := wheel.get_contact_body() as Node
	if ground == null or not ground.is_in_group(ROAD_GROUP):
		return CarWheel.Surface.DIRT
	if ground.is_in_group(KERB_GROUP):
		return CarWheel.Surface.KERB
	# Water runs off slopes. The road's shader does the same.
	if wheel.get_contact_normal().y > 0.994 and Puddles.is_water(wheel.get_contact_point(), wetness):
		return CarWheel.Surface.WET
	return CarWheel.Surface.ASPHALT


## The route is a bit smoother than the road, so leave more room.
func _get_grid_height() -> float:
	return 0.35


func _get_step() -> float:
	return 3.0
