class_name CarModel
extends Node3D
## Makes the wheels of the car model follow the physics wheels, and turns the steering wheel.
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

## The LaFerrari's steering wheel, the middle of its rim, and how far it leans back.
const LA_FERRARI_WHEEL: String = "LOD_A_STEERING_WHEEL_mm_cab_54"
const LA_FERRARI_WHEEL_PLACE := Vector3(0.330, 0.670, 0.540)
const LA_FERRARI_WHEEL_TILT: float = 14.7

const LA_FERRARI: String = "res://assets/cars/la_ferrari/scene.gltf"
const RED_PAINT: Material = preload("res://materials/car/paint.tres")


## One wheel: the physics part and the two visible parts that follow it.
class WheelVisual:
	var physics: CarWheel
	var spinning: Node3D
	var caliper: Node3D


## The brake lights take this long to reach full brightness, in seconds.
const LAMP_TIME: float = 0.08
## The LaFerrari's size, for its shadow. The other cars have it in their CarSpec.
const LA_FERRARI_LOW := Vector3(-0.98, 0.1, -2.15)
const LA_FERRARI_HIGH := Vector3(0.98, 1.15, 2.52)

## How much further the steering wheel turns than the front wheels. Real cars have 12 or
## more, but then your hands would never stop in a game.
@export_range(1.0, 16.0, 0.5) var steering_ratio: float = 7.0

var _wheels: Array[WheelVisual] = []
## The steering wheels, and how they are placed when the car drives straight.
var _steering_wheels: Dictionary[Node3D, Basis] = {}
var _wheel_angle: float = 0.0
var _last_wheel_angle: float = 0.0
## The parts with lamps.
var _lamps: Array[MeshInstance3D] = []
var _braking: float = 0.0
var _windows: Array[TintedWindow] = []


func _ready() -> void:
	var car := get_parent() as Car
	if car.spec != null and car.spec.model.resource_path != LA_FERRARI:
		_swap_model(car.spec.model)
		if car.spec.is_interior_always_shown:
			$Model.add_child(car.spec.interior.instantiate())
		for corner in CORNERS:
			_add_wheel(car.get_node(CORNERS[corner]) as CarWheel,
					find_child("Wheel" + corner, true, false) as Node3D,
					find_child("Caliper" + corner, true, false) as Node3D)
	else:
		_apply_paint(car.paint)
		_add_mirrors()
		_set_up_la_ferrari()
	add_steering_wheel(find_child("SteeringWheel", true, false) as Node3D)
	_lamps = CarLook.improve(self, car)
	if car.chosen_in_menu or car.is_on_show:
		CarLook.keep_detail(self, CarLook.PLAYER_DETAIL)
	elif car.spec != null:
		FarCar.add(self, car.spec.model, _lamps)
	if car.style != null and car.spec != null:
		_windows = CarStyler.apply(car.style, car.spec, self, _wheels)
	var is_la_ferrari := car.spec == null
	CarLook.add_shadow(self, LA_FERRARI_LOW if is_la_ferrari else car.spec.body_low,
			LA_FERRARI_HIGH if is_la_ferrari else car.spec.body_high,
			car.get_node("WheelFrontLeft").position, car.get_node("WheelRearLeft").position)
	var spec := car.spec if car.spec != null else CarList.get_car(0)
	(car.get_node("Headlights") as Headlights).set_up(
			_lamps, spec.headlight, spec.body_high.z, car.chosen_in_menu)
	_follow_wheels()


## Makes this part turn when the car steers. Its Z axis has to point at the driver.
func add_steering_wheel(steering_wheel: Node3D) -> void:
	if steering_wheel != null:
		_steering_wheels[steering_wheel] = steering_wheel.basis


## Tinted windows are clear from inside, so the driver can see the road.
func show_tint(is_tinted: bool) -> void:
	for window in _windows:
		window.show_tint(is_tinted)


## Puts the wheels and the calipers on one more render layer, for a light that is only for them.
func add_wheel_layer(layer: int) -> void:
	for wheel in _wheels:
		for node: Node3D in [wheel.spinning, wheel.caliper]:
			if node != null:
				for part in CarStyler.get_parts(node):
					(part as MeshInstance3D).layers |= layer


## Everything that bends in a crash: all but the wheels, the calipers and the steering wheel.
func get_body_parts() -> Array[MeshInstance3D]:
	var others: Array[Node] = []
	for wheel in _wheels:
		for node: Node3D in [wheel.spinning, wheel.caliper]:
			if node != null:
				others.append_array(CarStyler.get_parts(node))
	for steering_wheel in _steering_wheels:
		others.append_array(CarStyler.get_parts(steering_wheel))
	var parts: Array[MeshInstance3D] = []
	for part: MeshInstance3D in $Model.find_children("*", "MeshInstance3D", true, false):
		if part not in others:
			parts.append(part)
	return parts


func get_windows() -> Array[TintedWindow]:
	return _windows


## How the steering wheel is placed when the car drives straight.
func get_straight(steering_wheel: Node3D) -> Basis:
	return _steering_wheels[steering_wheel]


## How far the steering wheel is turned, in radians. Positive = left. Smooth between two
## steps of the physics, so use it in _process.
func get_wheel_angle() -> float:
	return lerpf(_last_wheel_angle, _wheel_angle, Engine.get_physics_interpolation_fraction())


func _swap_model(model: PackedScene) -> void:
	$Model.free()
	var new_model := model.instantiate()
	new_model.name = "Model"
	add_child(new_model)


func _add_wheel(physics: CarWheel, spinning: Node3D, caliper: Node3D) -> void:
	var wheel := WheelVisual.new()
	wheel.physics = physics
	wheel.spinning = spinning
	wheel.caliper = caliper
	_wheels.append(wheel)


func _set_up_la_ferrari() -> void:
	for group_name in WHEELS:
		var group := find_child(group_name, true, false) as Node3D
		var physics := get_parent().get_node(WHEELS[group_name]) as CarWheel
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

	# The Z axis points at the driver, like in the other models.
	var steering_wheel := _add_pivot(LA_FERRARI_WHEEL_PLACE)
	steering_wheel.name = "SteeringWheel"
	steering_wheel.basis = Basis(Vector3.RIGHT, deg_to_rad(LA_FERRARI_WHEEL_TILT)) * Basis(Vector3.UP, PI)
	find_child(LA_FERRARI_WHEEL, true, false).reparent(steering_wheel)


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
	var is_braking := car.is_handbrake_on() or car.get_braking() > 0.05
	var wanted := 1.0 if is_braking or car.held else 0.0
	if wanted != _braking:
		_braking = move_toward(_braking, wanted, delta / LAMP_TIME)
		CarLook.set_braking(_lamps, _braking)


func _add_pivot(centre: Vector3) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.position = centre
	return pivot


## The suspension moves the physics wheels up and down, so the model only copies them.
func _follow_wheels() -> void:
	var car := get_parent() as Node3D
	for wheel in _wheels:
		var steer := Basis(Vector3.UP, wheel.physics.steering)
		var spin := steer * Basis(Vector3.RIGHT, wheel.physics.spin_angle)
		wheel.spinning.global_transform = car.global_transform * Transform3D(spin, wheel.physics.position)
		if wheel.caliper != null:
			wheel.caliper.global_transform = car.global_transform * Transform3D(steer, wheel.physics.position)
	_last_wheel_angle = _wheel_angle
	_wheel_angle = (_wheels[0].physics.steering + _wheels[1].physics.steering) / 2.0 * steering_ratio
	for steering_wheel in _steering_wheels:
		steering_wheel.basis = _steering_wheels[steering_wheel] * Basis(Vector3.BACK, _wheel_angle)
