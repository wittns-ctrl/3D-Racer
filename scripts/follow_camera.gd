extends Camera3D
## Smoothly follows a target from behind. It ignores the target's roll and
## pitch, so the view stays level when the car flips.

## The object to follow.
@export var target: Node3D
## How far behind the target the camera sits.
@export_range(2.0, 20.0, 0.1, "suffix:m") var distance: float = 6.0
## How high above the target the camera sits.
@export_range(0.5, 10.0, 0.1, "suffix:m") var height: float = 2.6
## How far above the target's centre the camera looks.
@export_range(0.0, 5.0, 0.1, "suffix:m") var look_height: float = 1.0
## How quickly the camera catches up. Lower = looser.
@export_range(1.0, 30.0, 0.5) var position_smoothing: float = 12.0
## How quickly the camera swings round behind the car in a turn.
@export_range(0.5, 20.0, 0.5) var turn_smoothing: float = 4.0

var _yaw: float = 0.0


func _ready() -> void:
	if target == null:
		push_warning("FollowCamera has no target. Set one in the Inspector.")
		set_physics_process(false)
		return
	add_to_group("restartable")
	restart()


## Jumps straight to its place behind the target.
func restart() -> void:
	# Wait for the target to be put back first.
	await get_tree().physics_frame
	_yaw = _get_target_yaw()
	global_position = _get_wanted_position()
	_look_at_target()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	# 1 - exp(-x) gives the same smoothing at any physics rate.
	_yaw = lerp_angle(_yaw, _get_target_yaw(), 1.0 - exp(-turn_smoothing * delta))
	global_position = global_position.lerp(
			_get_wanted_position(), 1.0 - exp(-position_smoothing * delta))
	_look_at_target()


func _get_target_yaw() -> float:
	var forward := target.global_basis.z
	# When the car points almost straight up or down, keep the current angle.
	if Vector2(forward.x, forward.z).length() < 0.3:
		return _yaw
	return atan2(forward.x, forward.z)


func _get_wanted_position() -> Vector3:
	var behind := Vector3(0.0, height, -distance).rotated(Vector3.UP, _yaw)
	return target.global_position + behind


func _look_at_target() -> void:
	look_at(target.global_position + Vector3.UP * look_height)
