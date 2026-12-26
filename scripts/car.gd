class_name Car
extends RigidBody3D
## A drivable car. The front of the car points towards +Z. This script reads the driver
## and puts the car in its place. The physics are in CarDynamics (suspension, tyres,
## brakes, air), Powertrain (engine and gears) and DriverAssists (steering help).
## Select the Car node and change these values in the Inspector.

## Which car this is. Leave empty for the LaFerrari with the values below.
## Otherwise the car's own file in resources/cars/ replaces some of them.
@export var spec: CarSpec
## Use the car chosen in the main menu.
@export var chosen_in_menu: bool = false
## Only looked at from close by, as in the menu. It never becomes a simple model.
@export var is_on_show: bool = false

@export_group("Speed")
## Push of the engine, in newtons for each of two wheels at 165 km/h. Higher = more power.
@export_range(0.0, 12000.0, 50.0) var engine_power: float = 4200.0
## The speed at the redline in top gear.
@export_range(10.0, 300.0, 1.0, "suffix:km/h") var top_speed: float = 130.0
## Top speed when reversing.
@export_range(5.0, 100.0, 1.0, "suffix:km/h") var top_reverse_speed: float = 35.0

@export_group("Brakes")
## Strength of the normal brakes on every wheel.
@export_range(0.0, 200.0, 1.0) var brake_strength: float = 60.0

@export_group("Grip")
## Front tyre grip. Lower = the car turns less and slides wide.
@export_range(0.1, 10.0, 0.05) var front_grip: float = 2.2
## Rear tyre grip. Lower = the back slides out more easily.
@export_range(0.1, 10.0, 0.05) var rear_grip: float = 2.3

@export_group("Grass")
## The track to check for grass. Leave empty on maps without grass.
@export var track: Track
## Tyre grip and braking on grass, compared with the road. 1 = the same, 0.4 = very slippery.
@export_range(0.1, 1.0, 0.05) var grass_grip: float = 0.4
## How strongly grass slows the car down. 0 = not at all.
@export_range(0.0, 2.0, 0.05) var grass_drag: float = 0.3

@export_group("Steering")
## How far the front wheels can turn.
@export_range(5.0, 60.0, 0.5, "suffix:°") var low_speed_angle: float = 32.0

@export_group("Looks")
## The colour of the car. Leave empty for the model's own red paint.
@export var paint: Material
## The name shown in the race results.
@export var driver_name: String = "You"
## The colour of this car's dot on the map.
@export var map_color: Color = Color(0.85, 0.1, 0.08)

@export_group("Reset")
## How far above its current place the car is dropped when you reset it.
@export_range(0.2, 5.0, 0.1, "suffix:m") var reset_height: float = 0.8
## Falling below this height sends the car back to where it started.
@export var fall_limit: float = -10.0

## Below this speed (m/s) the car counts as stopped, so it can change direction.
const STOPPED_SPEED: float = 0.8
## Keep holding the brake this long after stopping, in seconds, and the car reverses.
## Pressing it again reverses at once.
const REVERSE_DELAY: float = 0.6

## How hard the engine is being asked to work, from 0 to 1. Used by the sound.
var throttle: float = 0.0
## Kept still on the grid. The driver can only rev the engine.
var held: bool = false
## The race is over for this car, so it brakes to a stop by itself.
var has_finished: bool = false

## What the driver is doing. Pedals go from 0 to 1. Steering goes from -1 (right)
## to 1 (left).
var accelerate_input: float = 0.0
var brake_input: float = 0.0
var steer_input: float = 0.0
var handbrake_input: bool = false
## Only does something when the Powertrain has nitrous.
var nitrous_input: bool = false

## Room between the middle of the car and the edge of the road after a reset.
const ROAD_EDGE_ROOM: float = 1.6
## The size the car's resistance to turning over was measured for.
const USUAL_LENGTH: float = 4.67

var _start_transform: Transform3D
## How much the driver brakes now, from 0 to 1. The brake key also reverses.
var _braking: float = 0.0
var _wants_reverse: bool = false
var _brake_was_pressed: bool = false
var _stopped_time: float = 0.0
var _checks_even: bool = false
## The direction the road under the car faces.
var _ground: Vector3 = Vector3.UP

var crash := CrashForces.new(self)
## What the player changed on this car. Rivals have none.
var style: CarStyle
## Grip in puddles compared with road tyres.
var puddle_grip: float = 1.0

@onready var handling: DriverAssists = $DriverAssists
@onready var dynamics: CarDynamics = $CarDynamics
@onready var powertrain: Powertrain = $Powertrain
@onready var easy_drift: EasyDrift = $EasyDrift
@onready var headlights: Headlights = $Headlights
## Front left, front right, rear left, rear right.
@onready var wheels: Array[CarWheel] = [
	$WheelFrontLeft, $WheelFrontRight, $WheelRearLeft, $WheelRearRight]


## Runs before the wheels and the model are set up, so they use the right car.
func _enter_tree() -> void:
	if chosen_in_menu:
		spec = CarList.get_car(GameSettings.car)
		style = CarStyle.load_for(GameSettings.car)
	if spec != null:
		_apply_spec()


func _ready() -> void:
	_start_transform = global_transform
	if track != null:
		top_speed *= track.speed_boost
		fall_limit = track.fall_limit
	add_to_group("restartable")
	add_to_group("cars")
	for wheel in wheels:
		wheel.set_home(wheel.position, wheel.wheel_radius)
	if spec != null:
		powertrain.drive = spec.drive


func _physics_process(delta: float) -> void:
	if global_position.y < fall_limit:
		if track != null:
			put_on_road(track.get_along(global_position))
		else:
			_place_car(_start_transform)

	crash.update(delta, _get_ground())
	_read_controls(delta)
	if has_finished:
		_stop_after_finish()
	easy_drift.update(delta)
	_read_pedals(delta)
	powertrain.update(delta, throttle, _wants_reverse)
	handling.update(delta)
	dynamics.update(delta)
	_slow_on_dirt()


func _apply_spec() -> void:
	map_color = spec.map_color
	engine_power = spec.engine_power
	top_speed = spec.top_speed
	brake_strength = spec.brake_strength
	front_grip = spec.front_grip
	rear_grip = spec.rear_grip
	if style != null:
		_apply_style()
	if spec.model.resource_path == CarModel.LA_FERRARI:
		# car.tscn is already the right shape for this one.
		return
	_place_wheel($WheelFrontLeft, spec.front_wheel, spec.front_radius, 1.0)
	_place_wheel($WheelFrontRight, spec.front_wheel, spec.front_radius, -1.0)
	_place_wheel($WheelRearLeft, spec.rear_wheel, spec.rear_radius, 1.0)
	_place_wheel($WheelRearRight, spec.rear_wheel, spec.rear_radius, -1.0)
	_shape_body(spec.body_low, spec.body_high)


## The tyres change the grip, and the dot on the map gets the colour of the paint.
func _apply_style() -> void:
	var grip := style.get_grip()
	front_grip *= grip.x
	rear_grip *= grip.y
	puddle_grip = grip.z
	var color := style.get_color(CarStyle.Part.PAINT)
	if color.a > 0.0:
		# Dark colours would be hard to see there.
		map_color = Color.from_hsv(color.h, color.s, maxf(color.v, 0.6))


func _place_wheel(wheel: CarWheel, middle: Vector3, radius: float, side: float) -> void:
	wheel.position = Vector3(middle.x * side, radius, middle.z)
	wheel.wheel_radius = radius


## Stretches the crash shapes to the size of this car.
func _shape_body(low: Vector3, high: Vector3) -> void:
	var body := $BodyCollision as CollisionShape3D
	var cabin := $CabinCollision as CollisionShape3D
	body.shape = _stretch(body.shape, Vector3(-0.98, 0.375, -2.15), Vector3(0.98, 0.8, 2.52),
			Vector3(low.x, 0.375, low.z), Vector3(high.x, 0.8, high.z))
	var points := (body.shape as ConvexPolygonShape3D).points
	for i in points.size():
		var widest := maxf(high.x * 0.95, absf(points[i].x))
		points[i].x = signf(points[i].x) * lerpf(absf(points[i].x), widest, spec.square_corners)
	(body.shape as ConvexPolygonShape3D).points = points
	cabin.shape = _stretch(cabin.shape, Vector3(-0.72, 0.75, -1.6), Vector3(0.72, 1.15, 1.35),
			Vector3(low.x * 0.73, 0.75, low.z * 0.74), Vector3(high.x * 0.73, high.y, high.z * 0.45))
	var length := (high.z - low.z) / USUAL_LENGTH
	inertia = Vector3(1774.0 * length * length, 1513.0 * length * length, 778.0)


func _stretch(shape: Shape3D, from_low: Vector3, from_high: Vector3,
		to_low: Vector3, to_high: Vector3) -> ConvexPolygonShape3D:
	var points := (shape as ConvexPolygonShape3D).points
	for i in points.size():
		var place := (points[i] - from_low) / (from_high - from_low)
		points[i] = to_low + place * (to_high - to_low)
	var stretched := ConvexPolygonShape3D.new()
	stretched.points = points
	return stretched


## Reads the player's keyboard or gamepad. Opponents have their own version.
func _read_controls(_delta: float) -> void:
	if Input.is_action_just_pressed("reset_car"):
		if track == null:
			reset_upright()
		elif not held:
			reset_to_road()
	if Input.is_action_just_pressed("headlights"):
		headlights.switch(not headlights.is_on)
	accelerate_input = Input.get_action_strength("accelerate")
	brake_input = Input.get_action_strength("brake")
	# In Godot, a positive steering angle turns left.
	steer_input = Input.get_axis("steer_right", "steer_left")
	handbrake_input = Input.is_action_pressed("handbrake")
	if GameSettings.auto_accelerate and brake_input == 0.0 and not held:
		accelerate_input = 1.0
	_follow_settings()
	nitrous_input = Input.is_action_pressed("nitrous")
	powertrain.is_manual = GameSettings.manual_gears
	if powertrain.is_manual:
		if Input.is_action_just_pressed("shift_up"):
			powertrain.shift_up()
		elif Input.is_action_just_pressed("shift_down"):
			powertrain.shift_down()


## The driving help the player chose.
func _follow_settings() -> void:
	dynamics.has_abs = GameSettings.abs_brakes
	handling.has_traction_control = GameSettings.traction_control
	handling.has_stability_control = GameSettings.stability_control
	handling.steering_speed = GameSettings.steering_speed / 100.0


## Takes over the pedals after the finish. The driver can still steer.
func _stop_after_finish() -> void:
	var is_moving := get_forward_speed() > STOPPED_SPEED * 2.0
	accelerate_input = 0.0
	brake_input = 0.4 if is_moving else 0.0
	handbrake_input = not is_moving


func get_start_position() -> Vector3:
	return _start_transform.origin


## Puts the car back where it started.
func restart() -> void:
	_place_car(_start_transform)
	powertrain.restart()


## Speed along the car's nose in m/s. Negative when rolling backwards.
func get_forward_speed() -> float:
	return linear_velocity.dot(global_basis.z)


## Turns the car the right way up where it is, facing the same way, and stops it.
func reset_upright() -> void:
	var forward := global_basis.z
	forward.y = 0.0
	if forward.length() < 0.1:
		# The car is standing on its nose or tail, so use its roof direction.
		forward = Vector3(global_basis.y.x, 0.0, global_basis.y.z)
	var yaw := atan2(forward.x, forward.z)
	var new_position := global_position + Vector3.UP * reset_height
	_place_car(Transform3D(Basis(Vector3.UP, yaw), new_position))


## Puts the car in the middle of the road, this far along it, facing forwards.
func put_on_road(along: float) -> void:
	_place_on_road(along, 0.0)


## Puts the car on the nearest free part of the road, facing forwards.
func reset_to_road() -> void:
	var along := track.get_along(global_position)
	var widest := track.road_width / 2.0 - ROAD_EDGE_ROOM
	var nearest := clampf(track.get_side_offset(global_position, along), -widest, widest)
	# If another car is there, try the middle, then the other side of the road.
	for side: float in [nearest, 0.0, -nearest]:
		if is_clear(track.get_spot(along, side)):
			_place_on_road(along, side)
			return
	_place_on_road(along, nearest)


## True if no other car is close to this place.
func is_clear(spot: Vector3, room: float = 3.0) -> bool:
	for other: Node3D in get_tree().get_nodes_in_group("cars") + get_tree().get_nodes_in_group("traffic"):
		if other != self and other.global_position.distance_to(spot) < room:
			return false
	return true


func _place_on_road(along: float, side: float) -> void:
	var spot := track.get_spot(along, side)
	var forward := track.get_spot(along + 2.0, side) - spot
	var facing := Basis(Vector3.UP, atan2(forward.x, forward.z))
	_place_car(Transform3D(facing, spot + Vector3.UP * 0.3))


func _place_car(new_transform: Transform3D) -> void:
	global_transform = new_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_wants_reverse = false
	crash.reset()
	for wheel in wheels:
		wheel.stop()
	handling.stop_moves()
	easy_drift.stop()
	reset_physics_interpolation()


## How far the front wheels can turn at the current speed, in radians.
func get_max_steering_angle() -> float:
	return handling.get_max_steering_angle()


## Distance between the front and rear axles.
func get_wheelbase() -> float:
	return wheels[0].home.z - wheels[2].home.z


## The direction the road under the car faces. In the air it stays what it was.
func _get_ground() -> Vector3:
	var sum := Vector3.ZERO
	for wheel in wheels:
		if wheel.is_in_contact():
			sum += wheel.get_contact_normal()
	if sum != Vector3.ZERO:
		_ground = sum.normalized()
	return _ground


## How hard the brakes are pressed, from 0 to 1.
func get_braking() -> float:
	return _braking


func is_handbrake_on() -> bool:
	return (handbrake_input and easy_drift.is_handbrake_free()) or held


## One pair of pedals does four things: speeding up, braking, and both in reverse.
func _read_pedals(delta: float) -> void:
	var speed := get_forward_speed()
	var was_pressed := _brake_was_pressed
	_brake_was_pressed = brake_input > 0.0
	# In any direction: after a spin, the car may be rolling backwards or sideways.
	var is_moving := linear_velocity.length() > STOPPED_SPEED
	_stopped_time = 0.0 if is_moving else _stopped_time + delta
	_braking = 0.0
	throttle = accelerate_input
	if accelerate_input > 0.0 and speed < -STOPPED_SPEED:
		_braking = accelerate_input
		throttle = 0.0
	elif brake_input > 0.0:
		if speed > STOPPED_SPEED or accelerate_input > 0.0:
			_wants_reverse = false
		elif not is_moving and (not was_pressed or _stopped_time > REVERSE_DELAY):
			_wants_reverse = true
		if _wants_reverse:
			throttle = brake_input
		else:
			_braking = brake_input
			# Braking comes first, but a little accelerator helps to hold a slide.
			throttle = accelerate_input * (1.0 - brake_input)
	if accelerate_input > 0.0 and _braking == 0.0:
		_wants_reverse = false
	if is_handbrake_on() and not held and not handling.is_drifting:
		# The handbrake opens the clutch.
		throttle = 0.0


## What each wheel stands on. The track knows its road, kerbs and puddles. Looking that up
## takes time, so each step does two of the wheels.
func find_surfaces() -> void:
	_checks_even = not _checks_even
	for i in 4:
		var wheel := wheels[i]
		if not wheel.is_in_contact():
			wheel.surface = CarWheel.Surface.AIR
		elif track == null:
			wheel.surface = CarWheel.Surface.ASPHALT
		elif (i % 2 == 0) == _checks_even or wheel.surface == CarWheel.Surface.AIR:
			wheel.surface = track.get_surface(wheel)


## Grass and gravel are soft, so they hold the car back.
func _slow_on_dirt() -> void:
	var on_dirt := 0
	for wheel in wheels:
		on_dirt += int(wheel.surface == CarWheel.Surface.DIRT)
	if on_dirt > 0:
		apply_central_force(-linear_velocity * mass * grass_drag * on_dirt / 4.0)
