class_name CarModel
extends Node3D
## Makes the wheels of the car model follow the physics wheels.
## This is only for looks. It never changes how the car drives.

const MIRROR: Material = preload("res://materials/car/mirror.tres")
## The glass of the two mirrors in the LaFerrari model.
const MIRRORS: Array[String] = ["Object_49", "Object_104"]
## The physics wheels, and the end of the name of their parts in most models:
## WheelFL and CaliperFL, for example.
const CORNERS: Dictionary[String, String] = {
	"FL": "WheelFrontLeft", "FR": "WheelFrontRight",
	"RL": "WheelRearLeft", "RR": "WheelRearRight",
}
## The LaFerrari model is built differently. These are its wheel groups, and the
## physics wheel each one follows.
const WHEELS: Dictionary[String, String] = {
	"LOD_A_TYRE_mm_tyre_37": "WheelFrontLeft",
	"LOD_A_TYRE_mm_tyre_003_0": "WheelFrontRight",
	"LOD_A_TYRE_mm_tyre_001_2": "WheelRearLeft",
	"LOD_A_TYRE_mm_tyre_002_1": "WheelRearRight",
}
## Brake calipers. They steer with the wheel but must not spin with it.
const CALIPERS: Array[String] = ["Object_90", "Object_7", "Object_17", "Object_12"]

const LA_FERRARI: String = "res://assets/cars/la_ferrari/scene.gltf"
const RED_PAINT: Material = preload("res://materials/car/paint.tres")


## One wheel: the physics part and the two visible parts that follow it.
class WheelVisual:
	var physics: VehicleWheel3D
	var mount_height: float
	var spinning: Node3D
	var caliper: Node3D
	## False until the physics has worked out where the wheel is.
	var is_measured: bool = false


## A parked car sinks this far into its suspension, in metres.
const SITS_LOWER: float = 0.036

## The brake lights take this long to reach full brightness, in seconds.
const LAMP_TIME: float = 0.08
## The LaFerrari's size, for its shadow. The other cars have it in their CarSpec.
const LA_FERRARI_LOW := Vector3(-0.98, 0.1, -2.15)
const LA_FERRARI_HIGH := Vector3(0.98, 1.15, 2.52)

var _wheels: Array[WheelVisual] = []
## The parts with lamps.
var _lamps: Array[MeshInstance3D] = []
var _braking: float = 0.0


func _ready() -> void:
	var car := get_parent() as Car
	if car.spec != null and car.spec.model.resource_path != LA_FERRARI:
		_swap_model(car.spec.model)
		for corner in CORNERS:
			_add_wheel(car.get_node(CORNERS[corner]) as VehicleWheel3D,
					find_child("Wheel" + corner, true, false) as Node3D,
					find_child("Caliper" + corner, true, false) as Node3D)
	else:
		_apply_paint(car.paint)
		_add_mirrors()
		_set_up_la_ferrari()
	_lamps = CarLook.improve(self, car)
	var is_la_ferrari := car.spec == null
	CarLook.add_shadow(car, LA_FERRARI_LOW if is_la_ferrari else car.spec.body_low,
			LA_FERRARI_HIGH if is_la_ferrari else car.spec.body_high)
	_follow_wheels()


func _swap_model(model: PackedScene) -> void:
	$Model.free()
	var new_model := model.instantiate()
	new_model.name = "Model"
	add_child(new_model)


func _add_wheel(physics: VehicleWheel3D, spinning: Node3D, caliper: Node3D) -> void:
	var wheel := WheelVisual.new()
	wheel.physics = physics
	wheel.mount_height = physics.position.y
	wheel.spinning = spinning
	wheel.caliper = caliper
	_wheels.append(wheel)


func _set_up_la_ferrari() -> void:
	for group_name in WHEELS:
		var group := find_child(group_name, true, false) as Node3D
		var physics := get_parent().get_node(WHEELS[group_name]) as VehicleWheel3D
		if group == null:
			push_error("Wheel '%s' is missing from the car model." % group_name)
			continue

		# Put both parts on the wheel's centre, so they turn around the axle.
		var centre := to_local(group.global_position)
		centre.x = physics.position.x
		var spinning := _add_pivot(centre)
		var caliper := _add_pivot(centre)
		for part in group.get_children():
			if String(part.name) in CALIPERS:
				part.reparent(caliper)
		group.reparent(spinning)
		_add_wheel(physics, spinning, caliper)


## The LaFerrari's mirrors are plain white in the model file.
func _add_mirrors() -> void:
	for part_name in MIRRORS:
		var part := find_child(part_name, true, false) as MeshInstance3D
		part.set_surface_override_material(0, MIRROR)


## Swaps the red paint on every part of the body for another colour.
func _apply_paint(paint: Material) -> void:
	if paint == null:
		return
	for part: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for surface in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(surface) == RED_PAINT:
				part.set_surface_override_material(surface, paint)


func _physics_process(delta: float) -> void:
	_follow_wheels()
	_update_lamps(delta)


func _update_lamps(delta: float) -> void:
	var car := get_parent() as Car
	var is_braking := car.handbrake_input or (car.brake_input > 0.05 and car.get_forward_speed() > 1.0)
	var wanted := 1.0 if is_braking or car.held else 0.0
	if wanted != _braking:
		_braking = move_toward(_braking, wanted, delta / LAMP_TIME)
		CarLook.set_braking(_lamps, _braking)


func _add_pivot(centre: Vector3) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = centre
	return pivot


func _follow_wheels() -> void:
	for wheel in _wheels:
		var physics := wheel.physics
		var centre := physics.position
		centre.y = wheel.mount_height - _get_true_suspension_length(wheel)
		# Go through global space, because this node is offset from the car.
		var car := get_parent() as Node3D
		var steer := Basis(Vector3.UP, physics.steering)
		# Godot mirrors its wheels front to back. Flip them back, or logos are reversed.
		var spin := physics.basis * Basis.FLIP_Z
		wheel.spinning.global_transform = car.global_transform * Transform3D(spin, centre)
		if wheel.caliper != null:
			wheel.caliper.global_transform = car.global_transform * Transform3D(steer, centre)


## Godot measures the suspension from one wheel radius above the mount but
## doesn't allow for it, so its wheels look sunk into the ground. This undoes it.
func _get_true_suspension_length(wheel: WheelVisual) -> float:
	var reported := wheel.mount_height - wheel.physics.position.y
	var radius := wheel.physics.wheel_radius
	if not wheel.is_measured:
		if is_zero_approx(reported):
			# The car has only just appeared, so show the wheels standing on the road.
			return wheel.mount_height - radius - SITS_LOWER
		wheel.is_measured = true
	var reach := wheel.physics.wheel_rest_length + radius
	return (reported + radius) * (reach + radius) / reach - 2.0 * radius
