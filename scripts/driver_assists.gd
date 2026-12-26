class_name DriverAssists
extends Node
## Helps the driver, because keys are not a steering wheel: it steers smoothly, less at
## high speed, counter-steers a little in slides, limits wheelspin, and slows down a
## spin. The car itself is only moved by its tyres, in CarDynamics.
##
## A drift isn't a special mode. It happens when the rear tyres really lose their grip:
## accelerate too hard out of a slow corner, for example. The drift key is in EasyDrift.

signal drift_started
signal drift_ended

@export var car: Car

@export_group("Steering")
## Higher = the wheels turn further.
@export_range(0.5, 1.5, 0.05) var steering_sensitivity: float = 1.0
## Seconds from straight to full steering when slow, and at 200 km/h.
@export_range(0.02, 1.0, 0.01, "suffix:s") var turn_in_time: float = 0.09
@export_range(0.02, 1.0, 0.01, "suffix:s") var turn_in_time_fast: float = 0.16
## Seconds for the wheels to straighten when you let go.
@export_range(0.02, 1.0, 0.01, "suffix:s") var straighten_time: float = 0.07
## 1 = the inner wheel turns exactly as much further as it should (Ackermann), 0 = both
## turn the same.
@export_range(0.0, 1.5, 0.05) var ackermann: float = 0.8

@export_group("Stability")
## How much of a slide the wheels correct by themselves.
@export_range(0.0, 1.5, 0.05) var counter_steer: float = 0.8
## Turns the car towards where you steer. 0 = only the tyres do that.
@export_range(0.0, 10.0, 0.1) var stability: float = 9.0
## The most it may push, in rad/s². Low = you can still spin.
@export_range(0.0, 20.0, 0.5) var stability_limit: float = 16.0
## Traction control: the most wheelspin, as a slip ratio. 0 = off.
@export_range(0.0, 1.0, 0.01) var wheelspin: float = 0.13
## The share of it that is left with full steering, so the tyres stay quiet when you
## accelerate through a corner.
@export_range(0.1, 1.0, 0.05) var corner_wheelspin: float = 0.4

## How firmly a car on two wheels is put back on four. 0 = it can roll over.
@export_range(0.0, 100.0, 1.0) var roll_help: float = 45.0
## Wheelspin allowed when setting off, as a slip ratio. It fades out by 43 km/h.
@export_range(0.0, 1.0, 0.01) var launch_wheelspin: float = 0.4

@export_group("Slides")
## A slide with a bigger angle than this counts as a drift, for the sounds, the smoke
## and the gearbox.
@export_range(3.0, 30.0, 1.0, "suffix:°") var drift_start_angle: float = 10.0
## The angle of a full drift. Past this, the spin help begins.
@export_range(10.0, 60.0, 1.0, "suffix:°") var drift_angle: float = 34.0
## How firmly the help slows down a spin. 0 = none, like a car without any help.
@export_range(0.0, 20.0, 0.5) var spin_help: float = 6.0
## Wheelspin allowed in a slide, as a slip ratio. The accelerator holds the drift.
@export_range(0.05, 2.0, 0.05) var slide_wheelspin: float = 0.45

@export_group("In the air")
## How firmly the car levels itself in the air, for smooth landings.
@export_range(0.0, 20.0, 0.5) var air_levelling: float = 4.0

## In rad/s².
const ROLL_HELP_LIMIT: float = 16.0
const MOST_LEAN: float = 0.86
## A drift ends at this share of the angle that starts it, so it doesn't flicker.
const END_SHARE: float = 0.55
const SLOWEST_DRIFT: float = 6.0
## Traction control is fully on from this speed, in m/s.
const LAUNCH_SPEED: float = 12.0
const SUDDEN_TURN: float = 1.2
const SUDDEN_TURN_SPEED: float = 14.0

## The player can switch these off in the settings.
var has_traction_control: bool = true
var has_stability_control: bool = true
## How quickly the wheels turn, compared with the times above.
var steering_speed: float = 1.0

var is_drifting: bool = false
## The angle between where the car points and where it goes, from 0 to 1.
var drift_amount: float = 0.0
## How suddenly the driver throws the car to the other side. For the tyre sound.
var flick: float = 0.0

var _air_time: float = 0.0
var _steer: float = 0.0


func _ready() -> void:
	add_to_group("restartable")


func restart() -> void:
	stop_moves()


## For when the car is put somewhere else.
func stop_moves() -> void:
	is_drifting = false
	drift_amount = 0.0
	flick = 0.0
	_steer = 0.0
	_air_time = 0.0


## Before the physics: reads the driver and turns the front wheels.
func update(delta: float) -> void:
	var on_ground := 0
	for wheel in car.wheels:
		on_ground += int(wheel.is_in_contact())
	_air_time = 0.0 if on_ground >= 2 else _air_time + delta
	_smooth_steering(delta)
	_watch_slide()
	_turn_wheels()


## The angle between the nose and the direction of travel, in radians. Positive = the car
## moves to the left of its nose.
func get_slide_angle() -> float:
	var ahead := car.get_forward_speed()
	if ahead < 4.0:
		return 0.0
	return atan2(car.linear_velocity.dot(car.global_basis.x), ahead)


## The same angle at the rear axle.
func _get_rear_angle() -> float:
	var ahead := car.get_forward_speed()
	if ahead < 4.0:
		return 0.0
	var to_axle := car.wheels[2].home.z - car.center_of_mass.z
	var aside := car.linear_velocity.dot(car.global_basis.x) \
			+ car.angular_velocity.dot(car.global_basis.y) * to_axle
	return atan2(aside, ahead)


## The most the front wheels turn at this speed: enough for the corner, plus the angle at
## which the tyres grip best.
func get_max_steering_angle() -> float:
	var speed := absf(car.get_forward_speed())
	var corner := atan(car.get_wheelbase() * car.dynamics.get_corner_grip(speed) / maxf(speed * speed, 1.0))
	var angle := (corner + deg_to_rad(car.dynamics.peak_slip_angle) * 0.6) * steering_sensitivity
	return minf(angle, deg_to_rad(car.low_speed_angle))


## How far the driver steers now, after smoothing: 1 = left, -1 = right.
func get_steering() -> float:
	return _steer


## False on grass and gravel, and in the air.
func is_on_road() -> bool:
	return _air_time < 0.25 and not _is_on_dirt()


## The slip ratio where traction control starts. Drifts need some wheelspin.
func get_wheelspin_limit() -> float:
	if wheelspin <= 0.0 or not has_traction_control:
		return INF
	if is_drifting:
		return slide_wheelspin
	# A little smoke when setting off.
	var slow := 1.0 - clampf(absf(car.get_forward_speed()) / LAUNCH_SPEED, 0.0, 1.0)
	return lerpf(wheelspin, maxf(wheelspin, launch_wheelspin), slow) \
			* lerpf(1.0, corner_wheelspin, absf(_steer))


## Turning force from the assists, for the whole physics step.
func get_torque(_delta: float) -> Vector3:
	var basis := car.global_basis
	var up := basis.y
	var push := Vector3.ZERO
	if _air_time > 0.0 or up.y < MOST_LEAN:
		var wanted := up.cross(Vector3.UP) * air_levelling
		push += (wanted - car.angular_velocity) * air_levelling
	else:
		push += _get_roll_help()
	if _air_time == 0.0:
		# Right after a crash, nobody can catch the car.
		push += up * _get_yaw_push(car.angular_velocity.dot(up)) * (1.0 - car.crash.shock)
	return basis * (basis.inverse() * push * car.inertia)


## Kerbs can throw both wheels of one side into the air. This brings them down again.
func _get_roll_help() -> Vector3:
	var touching: Array[int] = [0, 0]
	var ground := Vector3.ZERO
	for wheel in car.wheels:
		if wheel.is_in_contact():
			touching[0 if wheel.is_left else 1] += 1
			ground += wheel.get_contact_normal()
	if (touching[0] == 0) == (touching[1] == 0):
		return Vector3.ZERO
	var nose := car.global_basis.z
	var lean := car.global_basis.y.cross(ground.normalized()).dot(nose)
	var push := lean * roll_help - car.angular_velocity.dot(nose) * roll_help * 0.15
	return nose * clampf(push, -ROLL_HELP_LIMIT, ROLL_HELP_LIMIT)


func _get_yaw_push(turning: float) -> float:
	var speed := car.get_forward_speed()
	if speed < 6.0:
		return 0.0
	if car.easy_drift.is_active:
		return car.easy_drift.get_yaw_push(turning, _get_path_turning())
	if not has_stability_control:
		return 0.0
	var slide := get_slide_angle()
	if absf(slide) > deg_to_rad(drift_start_angle):
		# In a slide, only slow down a spin: the nose turning away much faster than the
		# car itself goes round the corner, at a large angle.
		var too_far := smoothstep(0.5, 1.2, absf(slide) / deg_to_rad(drift_angle))
		var spinning := turning - _get_path_turning()
		if spinning * slide > 0.0:
			# It is already coming back.
			return -spinning * spin_help * 0.35
		return clampf(-spinning * spin_help * too_far, -14.0, 14.0)
	var wanted := _steer * car.dynamics.get_corner_grip(speed) * 0.92 / speed
	var geometry := speed / car.get_wheelbase() * tan(absf(_steer) * get_max_steering_angle())
	wanted = clampf(wanted, -geometry, geometry)
	return clampf((wanted - turning) * stability, -stability_limit, stability_limit)


## How fast the direction of travel turns, in rad/s.
func _get_path_turning() -> float:
	var velocity := car.linear_velocity
	var side := car.dynamics.acceleration.x * cos(get_slide_angle()) \
			- car.dynamics.acceleration.z * sin(get_slide_angle())
	return side / maxf(velocity.length(), 5.0)


func _smooth_steering(delta: float) -> void:
	var wanted := car.steer_input
	var is_returning := absf(wanted) < absf(_steer) or wanted * _steer < 0.0
	var fast := clampf(car.get_forward_speed() * 3.6 / 200.0, 0.0, 1.0)
	var time := straighten_time if is_returning else lerpf(turn_in_time, turn_in_time_fast, fast)
	flick = move_toward(flick, 0.0, delta * 2.0)
	if car.get_forward_speed() > SUDDEN_TURN_SPEED and _air_time == 0.0 \
			and absf(wanted - _steer) > SUDDEN_TURN:
		flick = 1.0
	_steer = move_toward(_steer, wanted, delta * steering_speed / time)


func _turn_wheels() -> void:
	var angle := _steer * get_max_steering_angle()
	# Turning towards where the car goes. In normal corners that angle is tiny.
	var slide := get_slide_angle()
	if _air_time == 0.0:
		var share := 1.0 if is_drifting else smoothstep(deg_to_rad(4.0), deg_to_rad(12.0), absf(slide))
		if is_drifting:
			angle *= 0.6
		angle += slide * counter_steer * share
	var most := deg_to_rad(car.low_speed_angle)
	angle = clampf(angle, -most, most)
	# The inner wheel drives a smaller circle, so it turns further.
	var wheelbase := car.get_wheelbase()
	var half_width := absf(car.wheels[0].home.x)
	for wheel in car.wheels:
		if not wheel.is_front:
			continue
		var bend := tan(angle) / wheelbase
		var offset := half_width if wheel.is_left else -half_width
		var exact := atan(wheelbase * bend / (1.0 - bend * offset))
		wheel.steering = lerpf(angle, exact, ackermann)


## Notices a real slide of the rear tyres.
func _watch_slide() -> void:
	# Only when the middle and the back of the car both slide the same way. In a tight slow
	# corner, one of them always points away from its path.
	var middle := rad_to_deg(get_slide_angle())
	var rear := rad_to_deg(_get_rear_angle())
	var angle := minf(absf(middle), absf(rear)) if middle * rear > 0.0 else 0.0
	var is_fast := car.get_forward_speed() > SLOWEST_DRIFT
	var start := drift_start_angle * (END_SHARE if is_drifting else 1.0)
	var slides := is_fast and _air_time < 0.25 and angle > start and not _is_on_dirt()
	drift_amount = clampf(angle / drift_angle, 0.0, 1.0) if slides else 0.0
	if slides == is_drifting:
		return
	is_drifting = slides
	if slides:
		drift_started.emit()
	else:
		drift_ended.emit()


func _is_on_dirt() -> bool:
	var on_dirt := 0
	for wheel in car.wheels:
		on_dirt += int(wheel.surface == CarWheel.Surface.DIRT)
	return on_dirt >= 3
