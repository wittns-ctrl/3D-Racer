extends SceneTree
## Finds places for people beside a big track, and saves them in resources/tracks/people/.
## Run it again after changing a track or a route, with the track's number in TrackList:
##
##     godot --headless --path . -s tools/place_people.gd -- 2
##
## It feels the track with rays. Spectators only stand behind something solid, so no car
## can reach them, and sit on anything that rises like a grandstand.

const EYES: float = 1.6
## Nobody stands further from the road than this.
const FURTHEST: float = 34.0
const STAND_FROM: float = 9.0
const STAND_TO: float = 95.0
const ROW: float = 0.8
## The physics layer for the surfaces with a name.
const SURFACES: int = 8
## The start of the material names of real stands. Tents and roofs rise like a stand too.
const SEATS: Array[String] = [
	"Object2121", "Object11Mtl", "NODE.001", "GSTANDBASE", "328", "346", "352", "367", "gstands1",
	"Meshesbldgtexturedmaterialbldgpf", "Meshesbldgtexturedmaterialconcrtb", "gstand", "SEAT_", "CONCRETE_FUJI",
]
## Roofs over stands. The stands below them count, so these are left out here.
const ROOFS: Array[String] = ["ROOF_"]
## Seats and railings of Silverstone. People may touch these.
const FURNITURE: Array[String] = ["objects1", "metals1", "misc.", "structures"]
## The start of the material names of banks without seats, beside the grass in Scenery.GRASS.
const BANKS: Array[String] = [
	"Meshesrdgrass", "Meshesblyatcatimport2hillb", "Mesheshilla", "top2", "grass_NM", "sand", "SNOW_",
]
## More people than this only make the game slower.
const MOST_SITTING: int = 7000
const MOST_STANDING: int = 2600

var _track: ModelTrack
var _space: PhysicsDirectSpaceState3D
var _plan := CrowdPlan.new()
var _random := RandomNumberGenerator.new()
var _lap: float
var _seats: Dictionary[Vector3i, bool] = {}
## How far above the road people may stand.
var _highest: float = 5.0
var _lowest: float = -1.2


func _initialize() -> void:
	var number := int(OS.get_cmdline_user_args()[0])
	_random.seed = 40 + number
	_track = TrackList.make_track(number)
	root.add_child(_track)
	for step in 5:
		await physics_frame
	_space = _track.get_world_3d().direct_space_state
	_lap = _track.get_lap_length()
	if number == 1:
		# Monaco has pavements instead of stands. Nobody sits on its cliffs and roofs, or
		# walks on the water of the harbour.
		_highest = 1.3
		_lowest = -0.5
		_find_walks()
	else:
		_add_surfaces()
		await physics_frame
		await physics_frame
		_find_seats()
	_find_standing()
	_plan.sitting = _thin(_plan.sitting, MOST_SITTING)
	_plan.standing = _thin(_plan.standing, MOST_STANDING)
	var path := "res://resources/tracks/people/%s.res" % TrackList.routes[number].get_file().get_basename()
	ResourceSaver.save(_plan, path, ResourceSaver.FLAG_COMPRESS)
	print("P %s: %d standing, %d sitting, %d walks" % [path, _plan.standing.size(), _plan.sitting.size(), _plan.walks.size()])
	quit()


func _is_seat(hit: Dictionary) -> bool:
	var its_name: String = (hit.collider as Node).get_meta("material")
	return Scenery.starts_with_any(its_name, SEATS)


## One body for every surface, so that a ray can tell its material. Some stands are only for
## looks and have no collision in the game, so they need it here.
func _add_surfaces() -> void:
	for part: MeshInstance3D in _track.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("Decal"):
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.mesh.surface_get_material(surface)
			var its_name := material.resource_name if material != null else ""
			if Scenery.starts_with_any(its_name, Scenery.FOLIAGE + FURNITURE + ROOFS):
				continue
			var arrays := part.mesh.surface_get_arrays(surface)
			# Physics bodies ignore the scale of the model.
			var points: PackedVector3Array = part.global_transform * arrays[Mesh.ARRAY_VERTEX]
			var faces := PackedVector3Array()
			if arrays[Mesh.ARRAY_INDEX] == null:
				faces = points
			else:
				for index: int in arrays[Mesh.ARRAY_INDEX]:
					faces.append(points[index])
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var collision := CollisionShape3D.new()
			collision.shape = shape
			var body := StaticBody3D.new()
			body.collision_layer = SURFACES
			body.set_meta("material", its_name)
			body.add_child(collision)
			root.add_child(body)


## Grass and dirt: people stand there, because there are no seats.
func _is_bank(hit: Dictionary) -> bool:
	var its_name: String = (hit.collider as Node).get_meta("material")
	return Scenery.is_grass(its_name) or Scenery.starts_with_any(its_name, BANKS)


func _thin(places: PackedVector4Array, most: int) -> PackedVector4Array:
	var share := minf(float(most) / maxi(places.size(), 1), 1.0)
	var kept := PackedVector4Array()
	for place in places:
		if _random.randf() < share:
			kept.append(place)
	return kept


func _cast(from: Vector3, to: Vector3, layer: int = 1) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, layer))


func _is_kind(hit: Dictionary, group: StringName) -> bool:
	return (hit.collider as Node).is_in_group(group)


## True if this place is beside another part of the road.
func _is_near_road(spot: Vector3, room: float) -> bool:
	var along := _track.get_along(spot)
	var road := _track.get_spot(along, 0.0)
	return Vector2(spot.x - road.x, spot.z - road.z).length() < _track.road_width / 2.0 + room \
			and absf(spot.y - road.y) < 6.0


func _look_at_road(spot: Vector3) -> float:
	# Not all at exactly the same place.
	var road := _track.get_spot(_track.get_along(spot) + _random.randf_range(-6.0, 12.0), 0.0)
	return atan2(road.x - spot.x, road.z - spot.z)


## Stands: the ground rises 0.3 to 0.9 m for every metre away from the road, for a while.
func _find_seats() -> void:
	var step := 3.0
	for n in int(_lap / step):
		for side: float in [-1.0, 1.0]:
			var along := n * step
			var rows := int((STAND_TO - STAND_FROM) / ROW)
			var heights: Array[Vector3] = []
			var road := _track.get_spot(along, 0.0)
			for row in rows:
				heights.append(_find_seat_height(along, side * (STAND_FROM + row * ROW), road.y))
			var row := 0
			while row < rows - 6:
				var length := _count_rising(heights, row)
				if length >= 6:
					for r in range(row, row + length):
						_fill_seats(along, step, side * (STAND_FROM + r * ROW), heights[r].y)
				row += maxi(length, 1)


## The place on the ground there, under any roofs. INF if there is nothing.
func _find_seat_height(along: float, side: float, road_height: float) -> Vector3:
	var spot := _track.get_spot(along, side)
	var from := Vector3(spot.x, road_height + 32.0, spot.z)
	var end := Vector3(spot.x, road_height - 6.0, spot.z)
	# Look under roofs too.
	for layer in 4:
		var hit := _cast(from, end, SURFACES)
		if hit.is_empty():
			break
		var normal: Vector3 = hit.normal
		var place: Vector3 = hit.position
		if absf(normal.y) > 0.72 and _has_room(place, SURFACES):
			return place
		from = place + Vector3.DOWN * 0.3
	return Vector3(0, INF, 0)


func _has_room(place: Vector3, layer: int = 1) -> bool:
	return _cast(place + Vector3.UP * 0.25, place + Vector3.UP * 1.9, layer).is_empty()


func _count_rising(heights: Array[Vector3], first: int) -> int:
	var last := first
	for row in range(first + 1, heights.size()):
		# Steps can be flat for a moment, so compare with two rows before.
		var before := heights[maxi(row - 2, first)].y
		var rise := (heights[row].y - before) / (ROW * mini(row - first, 2))
		if not is_finite(rise) or rise < 0.22 or rise > 1.0:
			break
		last = row
	return last - first + 1


func _fill_seats(along: float, length: float, side: float, height: float) -> void:
	# Only where something solid stops the cars.
	var barrier := _find_barrier(along, signf(side), absf(side))
	if barrier < 0.0 or barrier > absf(side) - 0.8:
		return
	for n in int(length / 0.62):
		var place := along + n * 0.62
		var spot := _track.get_spot(place, side)
		var hit := _cast(Vector3(spot.x, height + 1.2, spot.z), Vector3(spot.x, height - 1.2, spot.z), SURFACES)
		if hit.is_empty():
			continue
		var up := absf((hit.normal as Vector3).y)
		var is_bank := _is_bank(hit)
		if not is_bank and not _is_seat(hit):
			continue
		# Groups of friends, further apart on a bank.
		var busy := 0.42 + 0.35 * sin(place * 0.21 + side * 0.9)
		if is_bank:
			busy = 0.3 * clampf(sin(place * 0.13) + sin(place * 0.41 + side * 0.7), 0.0, 1.0)
		if _random.randf() > busy or up < (0.86 if is_bank else 0.72):
			continue
		spot = hit.position
		# Two parts of the track can see the same stand.
		var cell := Vector3i(roundi(spot.x / 0.55), roundi(spot.y / 0.5), roundi(spot.z / 0.55))
		if _seats.has(cell) or _is_near_road(spot, 5.0) or not _has_room(spot, SURFACES):
			continue
		var look := _look_at_road(spot)
		if not _has_leg_room(spot, look):
			continue
		_seats[cell] = true
		var person := Vector4(spot.x, spot.y, spot.z, look)
		if is_bank or _random.randf() < 0.12:
			_plan.standing.append(person)
		else:
			_plan.sitting.append(person)


## False if a barrier or a wall goes through the legs.
func _has_leg_room(feet: Vector3, look: float) -> bool:
	var way := Vector3(sin(look), 0.0, cos(look))
	for height: float in [0.35, 0.6, 1.0]:
		var middle := feet + Vector3.UP * height
		for hit: Dictionary in [_cast(middle - way * 0.15, middle + way * 0.65, SURFACES),
				_cast(middle + way * 0.65, middle - way * 0.15, SURFACES)]:
			# The seats of the row in front are fine, but not the board before the first row.
			if not hit.is_empty() and (not _is_seat(hit) or absf((hit.normal as Vector3).y) < 0.2):
				return false
	return true


## Behind the barriers, in groups. More of them at corners.
func _find_standing() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var along := 0.0
	while along < _lap:
		for side: float in [-1.0, 1.0]:
			var busy := noise.get_noise_2d(along, side * 400.0) + clampf(_track.get_bend(along) * 14.0, 0.0, 0.3)
			if busy < 0.02:
				continue
			var barrier := _find_barrier(along, side)
			if barrier < 0.0:
				continue
			for row in 3:
				if _random.randf() < 0.25 + busy:
					_try_standing(along + _random.randf_range(-0.4, 0.4), side, barrier + 0.9 + row * 0.85)
		along += 1.1


## Distance to the first solid thing beside the road that would stop a car, or -1.
func _find_barrier(along: float, side: float, furthest: float = FURTHEST) -> float:
	var start := _track.get_spot(along, side * (_track.road_width / 2.0 + 0.5)) + Vector3.UP * 0.55
	var out := _track.get_spot(along, side * (_track.road_width / 2.0 + 1.5)) + Vector3.UP * 0.55 - start
	out.y = 0.0
	out = out.normalized()
	var hit := _cast(start, start + out * furthest)
	# The sides of a guard rail slope, but the ground slopes less.
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.85:
		return -1.0
	return _track.road_width / 2.0 + 0.5 + start.distance_to(hit.position)


func _try_standing(along: float, side: float, far: float) -> void:
	var road := _track.get_spot(along, 0.0)
	var spot := _track.get_spot(along, side * far)
	var hit := _cast(Vector3(spot.x, road.y + 5.5, spot.z), Vector3(spot.x, road.y - 3.0, spot.z))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.8:
		return
	var feet: Vector3 = hit.position
	if feet.y - road.y < _lowest or feet.y - road.y > _highest or _is_near_road(feet, 1.5) or not _has_room(feet):
		return
	# On top of the barrier, or inside a wall.
	for angle in 8:
		var way := Vector3.RIGHT.rotated(Vector3.UP, angle * TAU / 8.0) * 0.4
		var middle := feet + Vector3.UP * 0.9
		if not _cast(middle, middle + way).is_empty() or not _cast(middle + way, middle).is_empty():
			return
		var edge := _cast(middle + way, middle + way + Vector3.DOWN * 1.3)
		if edge.is_empty() or absf((edge.position as Vector3).y - feet.y) > 0.4:
			return
	# They want to see the road. Fences and the barrier are allowed close to them.
	var eyes := feet + Vector3.UP * EYES
	var goal := road + Vector3.UP * 0.8
	var sight := _cast(eyes + (goal - eyes).normalized() * minf(3.0, eyes.distance_to(goal) * 0.5), goal)
	if not sight.is_empty() and (sight.position as Vector3).distance_to(goal) > 1.0:
		return
	_plan.standing.append(Vector4(feet.x, feet.y, feet.z, _look_at_road(feet)))


## Pavements behind a railing: the same free distance beside the road for at least 18 m.
func _find_walks() -> void:
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array()
		var along := 0.0
		while along < _lap + 3.0:
			var spot := _find_pavement(along, side)
			if path.is_empty():
				if is_finite(spot.y):
					path.append(spot)
			elif is_finite(spot.y) and path[-1].distance_to(spot) < 4.5 and absf(path[-1].y - spot.y) < 0.6 and _is_open(path[-1], spot):
				path.append(spot)
			else:
				if path.size() >= 7:
					_plan.walks.append(path)
				path = PackedVector3Array()
			along += 3.0
		if path.size() >= 7:
			_plan.walks.append(path)


func _find_pavement(along: float, side: float) -> Vector3:
	var nothing := Vector3(0, INF, 0)
	var barrier := _find_barrier(along, side)
	if barrier < 0.0 or barrier > 20.0:
		return nothing
	var road := _track.get_spot(along, 0.0)
	var spot := _track.get_spot(along, side * (barrier + 1.3))
	var hit := _cast(Vector3(spot.x, road.y + 3.0, spot.z), Vector3(spot.x, road.y - 1.5, spot.z))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.95 or not _has_room(hit.position):
		return nothing
	if (hit.position as Vector3).y - road.y < _lowest:
		return nothing
	return hit.position


func _is_open(from: Vector3, to: Vector3) -> bool:
	var side := (to - from).cross(Vector3.UP).normalized() * 0.8
	for shift: Vector3 in [Vector3.ZERO, side, -side * 0.4]:
		var up := Vector3.UP * 0.8 + shift
		if not _cast(from + up, to + up).is_empty() or not _cast(to + up, from + up).is_empty():
			return false
		if _cast(to + up, to + shift + Vector3.DOWN * 0.4).is_empty():
			return false
	return true
