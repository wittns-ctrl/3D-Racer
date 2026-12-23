extends RigidBody3D
## A traffic cone that goes back to its place when the game is restarted.

var _start_transform: Transform3D


func _ready() -> void:
	_start_transform = global_transform
	add_to_group("restartable")


func restart() -> void:
	global_transform = _start_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
