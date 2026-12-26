class_name TrackBarrier
extends StaticBody3D
## A red and white concrete barrier along a closed line, which cars can't get through.

const PAINT: Material = preload("res://materials/track/barrier_paint.tres")
const HEIGHT: float = 1.0
const THICKNESS: float = 0.4
## It reaches this far into the ground, so no gap shows on a slope.
const DEPTH: float = 0.7
## One picture of the paint covers this many metres.
const PICTURE_LENGTH: float = 8.0
## Points of the line in one piece. Short pieces are quicker to draw, and get enough lamps on phones.
const PIECE: int = 36
## Cars slide along it instead of sticking to it.
const FRICTION: float = 0.2


## The line is the foot of the barrier on the side of the road. The barrier stands to the right of
## it, or to the left.
static func make(line: PackedVector3Array, is_right: bool) -> TrackBarrier:
	var barrier := TrackBarrier.new()
	barrier.name = "BarrierRight" if is_right else "BarrierLeft"
	var surface := PhysicsMaterial.new()
	surface.friction = FRICTION
	barrier.physics_material_override = surface
	var count := line.size()
	var away := PackedVector3Array()
	var along := PackedFloat32Array([0.0])
	for i in count:
		var ahead := line[(i + 1) % count] - line[i - 1]
		ahead.y = 0.0
		var side := ahead.normalized().cross(Vector3.UP)
		away.append(side if is_right else -side)
		along.append(along[i] + line[i].distance_to(line[(i + 1) % count]))
	# A whole number of pictures fits into the lap.
	var pictures := roundf(along[count] / PICTURE_LENGTH) / along[count]
	for first in range(0, count, PIECE):
		barrier._add_piece(line, away, along, pictures, first, mini(PIECE, count - first), is_right)
	return barrier


func _add_piece(line: PackedVector3Array, away: PackedVector3Array, along: PackedFloat32Array,
		pictures: float, first: int, length: int, is_right: bool) -> void:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var places := PackedVector2Array()
	var corners := PackedInt32Array()
	var count := line.size()
	# The front, the top and the back: where each starts and ends (across, up), and its paint.
	var strips: Array[Array] = [
		[Vector2(0.0, -DEPTH), Vector2(0.0, HEIGHT), 1.0, 0.12],
		[Vector2(0.0, HEIGHT), Vector2(THICKNESS, HEIGHT), 0.12, 0.0],
		[Vector2(THICKNESS, HEIGHT), Vector2(THICKNESS, -DEPTH), 0.0, 1.0],
	]
	for strip in strips.size():
		var start: Vector2 = strips[strip][0]
		var end: Vector2 = strips[strip][1]
		var base := spots.size()
		for n in length + 1:
			var i := (first + n) % count
			var out := away[i]
			spots.append(line[i] + out * start.x + Vector3.UP * start.y)
			spots.append(line[i] + out * end.x + Vector3.UP * end.y)
			var normal: Vector3 = [-out, Vector3.UP, out][strip]
			normals.append(normal)
			normals.append(normal)
			var u := along[first + n] * pictures
			places.append(Vector2(u, strips[strip][2]))
			places.append(Vector2(u, strips[strip][3]))
			if n < length:
				var a := base + n * 2
				var order: Array[int] = [a, a + 1, a + 2, a + 2, a + 1, a + 3]
				if is_right:
					order.reverse()
				corners.append_array(order)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = PAINT
	add_child(piece)
	var faces := PackedVector3Array()
	for corner in corners:
		faces.append(spots[corner])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	add_child(collision)
