class_name FollowCamera
extends Camera3D
## Shows the car from different places: from behind, from the driver's seat, and
## from the bonnet and bumper. Press C, or X on a gamepad, for the next view.

enum View { CHASE, FAR, COCKPIT, BONNET, BUMPER }

## The car to follow.
@export var target: Car

@export_group("From behind")
## How far behind the car the camera sits.
@export_range(2.0, 20.0, 0.1, "suffix:m") var distance: float = 6.0
## How high above the car the camera sits.
@export_range(0.5, 10.0, 0.1, "suffix:m") var height: float = 2.6
## How far above the car's centre the camera looks.
@export_range(0.0, 5.0, 0.1, "suffix:m") var look_height: float = 1.0
## The far view is this many times further away.
@export_range(1.0, 3.0, 0.1) var far_view: float = 1.6
## How quickly the camera catches up. Lower = looser.
@export_range(1.0, 30.0, 0.5) var position_smoothing: float = 12.0
## How quickly the camera swings round behind the car in a turn.
@export_range(0.5, 20.0, 0.5) var turn_smoothing: float = 4.0

@export_group("On the car")
## How wide the view is from the driver's seat.
@export_range(40.0, 110.0, 1.0, "suffix:°") var cockpit_fov: float = 72.0
## How far down the driver looks.
@export_range(-20.0, 20.0, 0.5, "suffix:°") var cockpit_tilt: float = 3.0

## Places on the car are measured from the ground, which is this far above the
## middle of the car's physics body.
const GROUND_OFFSET: float = 0.0362

var view: View
var _yaw: float = 0.0

@onready var _outside_fov: float = fov


func _ready() -> void:
	if target == null:
		push_warning("FollowCamera has no target. Set one in the Inspector.")
		set_physics_process(false)
		return
	add_to_group("restartable")
	_set_view(GameSettings.camera_view as View)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("change_camera"):
		_set_view((view + 1) % View.size() as View)
		GameSettings.camera_view = view
		GameSettings.save()


## Jumps straight to its place behind the car.
func restart() -> void:
	# Wait for the car to be put back first.
	await get_tree().physics_frame
	_yaw = _get_target_yaw()
	if _is_on_car():
		_sit_on_car()
	else:
		global_position = _get_wanted_position()
		_look_at_target()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	# 1 - exp(-x) gives the same smoothing at any physics rate.
	_yaw = lerp_angle(_yaw, _get_target_yaw(), 1.0 - exp(-turn_smoothing * delta))
	if _is_on_car():
		_sit_on_car()
		return
	global_position = global_position.lerp(
			_get_wanted_position(), 1.0 - exp(-position_smoothing * delta))
	_look_at_target()


func _set_view(new_view: View) -> void:
	view = new_view
	fov = cockpit_fov if view == View.COCKPIT else _outside_fov
	# Inside the car, things are much closer to the camera.
	near = 0.03 if _is_on_car() else 0.1
	restart()


func _is_on_car() -> bool:
	return view >= View.COCKPIT


## Fixed to the car, so it leans and shakes with it.
func _sit_on_car() -> void:
	var spec := target.spec
	var place := Vector3.ZERO
	var tilt := 0.0
	match view:
		View.COCKPIT:
			place = spec.cockpit_view if spec != null else Vector3(0.37, 0.97, 0.0)
			tilt = cockpit_tilt
		View.BONNET:
			place = spec.bonnet_view if spec != null else Vector3(0.0, 0.98, 0.85)
			tilt = cockpit_tilt
		View.BUMPER:
			place = spec.bumper_view if spec != null else Vector3(0.0, 0.5, 2.56)
	place.y += GROUND_OFFSET
	# Cameras look along -Z, but the car's front is +Z, so turn round.
	var facing := Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -deg_to_rad(tilt))
	global_transform = target.global_transform * Transform3D(facing, place)


func _get_target_yaw() -> float:
	var forward := target.global_basis.z
	# When the car points almost straight up or down, keep the current angle.
	if Vector2(forward.x, forward.z).length() < 0.3:
		return _yaw
	return atan2(forward.x, forward.z)


func _get_wanted_position() -> Vector3:
	var scale_by := far_view if view == View.FAR else 1.0
	var behind := Vector3(0.0, height * scale_by, -distance * scale_by).rotated(Vector3.UP, _yaw)
	return target.global_position + behind


func _look_at_target() -> void:
	look_at(target.global_position + Vector3.UP * look_height)
