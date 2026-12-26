class_name FollowCamera
extends Camera3D
## Shows the car from different places: from behind, from the driver's seat, and
## from the bonnet and bumper. Press C, or X on a gamepad, for the next view. Hold
## B, or LB on a gamepad, to look behind.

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

@export_group("Speed")
## How much wider the view gets at top speed, which makes it feel faster. The
## driver's seat gets half of this. 0 = off.
@export_range(0.0, 30.0, 1.0, "suffix:°") var speed_widening: float = 12.0

@export_group("On the car")
## How wide the view is from the driver's seat.
@export_range(40.0, 110.0, 1.0, "suffix:°") var cockpit_fov: float = 72.0
## How far down the driver looks.
@export_range(-20.0, 20.0, 0.5, "suffix:°") var cockpit_tilt: float = 3.0

## Places on the car are measured from the ground, which is this far above the
## middle of the car's physics body.
const GROUND_OFFSET: float = 0.0362

## How quickly the view gets wider and narrower.
const WIDENING_SMOOTHING: float = 4.0
## Height of the camera at the back of the car, for looking behind.
const BEHIND_HEIGHT: float = 0.95

## The other cars have their places in their CarSpec.
const LA_FERRARI_EYES := Vector3(0.34, 0.93, -0.14)

var view: View
var _cockpit := Cockpit.new()
var _is_looking_behind: bool = false
var _normal_fov: float
var _widening: float = 0.0
var _yaw: float = 0.0

@onready var _outside_fov: float = fov


func _ready() -> void:
	if target == null:
		push_warning("FollowCamera has no target. Set one in the Inspector.")
		set_physics_process(false)
		return
	add_to_group("restartable")
	target.add_child.call_deferred(_cockpit)
	_cockpit.set_up(target)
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


func _process(delta: float) -> void:
	if target == null:
		return
	var ratio := clampf(target.get_forward_speed() * 3.6 / target.top_speed, 0.0, 1.0)
	var most := speed_widening * (0.5 if view == View.COCKPIT else 1.0)
	var smoothing := 1.0 - exp(-WIDENING_SMOOTHING * delta)
	var wanted := most * ratio * ratio if GameSettings.speed_effect else 0.0
	_widening = lerpf(_widening, wanted, smoothing)
	fov = (_outside_fov if _is_looking_behind else _normal_fov + _widening) + GameSettings.field_of_view


func _physics_process(delta: float) -> void:
	_look_behind(Input.is_action_pressed("look_behind"))
	if _is_looking_behind:
		_yaw = _get_target_yaw()
		_sit_at_back()
		return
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
	_normal_fov = cockpit_fov if view == View.COCKPIT else _outside_fov
	# Inside the car, things are much closer to the camera.
	near = 0.03 if _is_on_car() else 0.1
	_widening = 0.0
	_show_cockpit()
	restart()


func _show_cockpit() -> void:
	_cockpit.turn_on(view == View.COCKPIT and not _is_looking_behind)


## Starts or stops looking behind, by jumping there instead of swinging round.
func _look_behind(wanted: bool) -> void:
	if wanted == _is_looking_behind:
		return
	_is_looking_behind = wanted
	_show_cockpit()
	if wanted:
		_sit_at_back()
	elif not _is_on_car():
		global_position = _get_wanted_position()
		_look_at_target()
	else:
		_sit_on_car()
	reset_physics_interpolation()


func _sit_at_back() -> void:
	var back := target.spec.body_low.z if target.spec != null else -2.15
	var place := Vector3(0.0, BEHIND_HEIGHT + GROUND_OFFSET, back - 0.1)
	# Cameras look along -Z, which is backwards for the car.
	global_transform = target.global_transform * Transform3D(Basis.IDENTITY, place)


func _is_on_car() -> bool:
	return view >= View.COCKPIT


## Fixed to the car, so it leans and shakes with it.
func _sit_on_car() -> void:
	var spec := target.spec
	var place := Vector3.ZERO
	var tilt := 0.0
	match view:
		View.COCKPIT:
			place = spec.cockpit_view if spec != null else LA_FERRARI_EYES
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
