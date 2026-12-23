@tool
extends StaticBody3D
## A wedge that rises towards +Z. Change its size in the Inspector.

## Width, height and length of the ramp in metres.
@export var size: Vector3 = Vector3(6.0, 1.5, 10.0):
	set(value):
		size = value.max(Vector3(0.1, 0.1, 0.1))
		if is_node_ready():
			_build()


func _ready() -> void:
	_build()


func _build() -> void:
	# A prism whose top edge is pushed fully to one side is a wedge.
	var prism := PrismMesh.new()
	prism.left_to_right = 1.0
	prism.size = Vector3(size.z, size.y, size.x)
	$Mesh.mesh = prism
	$Mesh.position.y = size.y / 2.0

	var x := size.x / 2.0
	var z := size.z / 2.0
	var wedge := ConvexPolygonShape3D.new()
	wedge.points = PackedVector3Array([
		Vector3(-x, 0.0, -z), Vector3(x, 0.0, -z),
		Vector3(-x, 0.0, z), Vector3(x, 0.0, z),
		Vector3(-x, size.y, z), Vector3(x, size.y, z),
	])
	$Collision.shape = wedge
